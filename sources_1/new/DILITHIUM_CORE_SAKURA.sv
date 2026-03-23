`timescale 1ns/1ps

module DILITHIUM_CORE_SAKURA #(
    parameter int SIGNATURE_WORDS = 16   // 回读签名的 32-bit 字数；按需扩大
) (
    input               clk,
    input               rst,

    // 控制接口
    input       [31:0]  mldsa_ctrl_i,
    input               start_keygen_i,
    input               start_sign_i,
    input               start_verify_i,
    input               message_ready_i,

    // 数据接口
    input       [511:0] entropy_i,
    input       [511:0] message_i,
    input       [255:0] sign_rnd_i,
    output reg  [511:0] signature_o,

    // 状态/中断
    output reg  [2:0]   status_o,
    output reg          busy_o,
    output reg          error_intr_o,
    output reg          notif_intr_o,

    // 侧信道触发
    output reg          signing_trigger_o,
    output reg          ntt_trigger_o,
    output reg          sampling_trigger_o
);

    // --------------------------------------------------------------------
    // 1. ABR 寄存器地址映射（完整声明）
    // --------------------------------------------------------------------
    localparam [31:0] MLDSA_CTRL_ADDR        = 32'h0000;
    localparam [31:0] MLDSA_STATUS_ADDR      = 32'h0004;

    localparam [31:0] ABR_ENTROPY_ADDR [0:15] = '{
        32'h0100, 32'h0104, 32'h0108, 32'h010C,
        32'h0110, 32'h0114, 32'h0118, 32'h011C,
        32'h0120, 32'h0124, 32'h0128, 32'h012C,
        32'h0130, 32'h0134, 32'h0138, 32'h013C
    };

    localparam [31:0] MLDSA_SIGN_RND_ADDR [0:7] = '{
        32'h0200, 32'h0204, 32'h0208, 32'h020C,
        32'h0210, 32'h0214, 32'h0218, 32'h021C
    };

    localparam [31:0] MLDSA_MSG_ADDR [0:15] = '{
        32'h0300, 32'h0304, 32'h0308, 32'h030C,
        32'h0310, 32'h0314, 32'h0318, 32'h031C,
        32'h0320, 32'h0324, 32'h0328, 32'h032C,
        32'h0330, 32'h0334, 32'h0338, 32'h033C
    };

    localparam [31:0] MLDSA_MSG_STROBE_ADDR  = 32'h0340;
    localparam [31:0] MLDSA_CTX_CFG_ADDR     = 32'h0344;
    localparam [31:0] MLDSA_CTX_ADDR [0:63] = '{
        32'h0348, 32'h034C, 32'h0350, 32'h0354,
        32'h0358, 32'h035C, 32'h0360, 32'h0364,
        32'h0368, 32'h036C, 32'h0370, 32'h0374,
        32'h0378, 32'h037C, 32'h0380, 32'h0384,
        32'h0388, 32'h038C, 32'h0390, 32'h0394,
        32'h0398, 32'h039C, 32'h03A0, 32'h03A4,
        32'h03A8, 32'h03AC, 32'h03B0, 32'h03B4,
        32'h03B8, 32'h03BC, 32'h03C0, 32'h03C4,
        32'h03C8, 32'h03CC, 32'h03D0, 32'h03D4,
        32'h03D8, 32'h03DC, 32'h03E0, 32'h03E4,
        32'h03E8, 32'h03EC, 32'h03F0, 32'h03F4,
        32'h03F8, 32'h03FC, 32'h0400, 32'h0404,
        32'h0408, 32'h040C, 32'h0410, 32'h0414,
        32'h0418, 32'h041C, 32'h0420, 32'h0424,
        32'h0428, 32'h042C, 32'h0430, 32'h0434,
        32'h0438, 32'h043C, 32'h0440, 32'h0444
    };

    localparam [31:0] MLDSA_EXTERNAL_MU_ADDR [0:15] = '{
        32'h0500, 32'h0504, 32'h0508, 32'h050C,
        32'h0510, 32'h0514, 32'h0518, 32'h051C,
        32'h0520, 32'h0524, 32'h0528, 32'h052C,
        32'h0530, 32'h0534, 32'h0538, 32'h053C
    };

    localparam [31:0] MLDSA_SIGNATURE_ADDR_BASE = 32'h4000; // 外部 mem: 1157 × 32-bit
    localparam [31:0] MLDSA_PUBKEY_ADDR_BASE    = 32'h6000; // 648 × 32-bit
    localparam [31:0] MLDSA_PRIV_OUT_ADDR_BASE  = 32'h8000; // 1224 × 32-bit
    localparam [31:0] MLDSA_PRIV_IN_ADDR_BASE   = 32'hA000; // 1224 × 32-bit
    localparam [31:0] MLDSA_VERIFY_RES_ADDR [0:15] = '{
        32'h4600, 32'h4604, 32'h4608, 32'h460C,
        32'h4610, 32'h4614, 32'h4618, 32'h461C,
        32'h4620, 32'h4624, 32'h4628, 32'h462C,
        32'h4630, 32'h4634, 32'h4638, 32'h463C
    };

    // 若需要使用中断寄存器或 KV 接口，可继续在此处列出
    // intr_block 基地址 0x8100；KV 相关地址 0x8000、0xC000 等

    // --------------------------------------------------------------------
    // 2. AHB-Lite 主控信号
    // --------------------------------------------------------------------
    localparam int AHB_ADDR_W = 32;
    localparam int AHB_DATA_W = 64;

    logic [AHB_ADDR_W-1:0] haddr;
    logic [AHB_DATA_W-1:0] hwdata;
    logic                  hsel, hwrite, hready, hresp, hreadyout;
    logic [1:0]            htrans;
    logic [2:0]            hsize;
    logic [AHB_DATA_W-1:0] hrdata;

    abr_mem_if abr_memory_export();

    abr_top #(
        .MASKING_EN(1),
        .SRAM_LATENCY(1),
        .AHB_ADDR_WIDTH(AHB_ADDR_W),
        .AHB_DATA_WIDTH(AHB_DATA_W),
        .CLIENT_DATA_WIDTH(32)
    ) u_abr_top (
        .clk   (clk),
        .rst_b (~rst),

        .haddr_i (haddr),
        .hwdata_i(hwdata),
        .hsel_i  (hsel),
        .hwrite_i(hwrite),
        .hready_i(hready),
        .htrans_i(htrans),
        .hsize_i (hsize),

        .hresp_o    (hresp),
        .hreadyout_o(hreadyout),
        .hrdata_o   (hrdata),

        .abr_memory_export(abr_memory_export),

        .debugUnlock_or_scan_mode_switch(1'b0),
        .busy_o  (),
        .error_intr(),
        .notif_intr()
    );

    assign hready = 1'b1;
    assign hresp  = 1'b0;

    // --------------------------------------------------------------------
    // 3. 控制状态机（同前版本，但引用了完整地址表）
    // --------------------------------------------------------------------
    typedef enum logic [3:0] {
        ST_IDLE,
        ST_LOAD_ENTROPY,
        ST_LOAD_SIGNRND,
        ST_LOAD_MSG,
        ST_SET_STROBE,
        ST_WRITE_CTRL,
        ST_POLL_STATUS,
        ST_READ_SIGNATURE,
        ST_DONE,
        ST_ERROR
    } state_e;

    state_e state, state_n;
    logic [5:0] word_idx;
    logic       ahb_req, ahb_wr;
    logic [31:0] ahb_addr, ahb_wdata32, ahb_rdata32;
    logic       ahb_ready;

    assign haddr  = ahb_addr;
    assign hwdata = {32'b0, ahb_wdata32};
    assign hwrite = ahb_wr;
    assign hsel   = ahb_req;
    assign htrans = ahb_req ? 2'b10 : 2'b00;
    assign hsize  = 3'b010;

    always_ff @(posedge clk or posedge rst) begin
        if (rst) begin
            state        <= ST_IDLE;
            word_idx     <= '0;
            status_o     <= 3'b000;
            busy_o       <= 1'b0;
            notif_intr_o <= 1'b0;
            error_intr_o <= 1'b0;
            signature_o  <= '0;
            signing_trigger_o  <= 1'b0;
            ntt_trigger_o      <= 1'b0;
            sampling_trigger_o <= 1'b0;
        end else begin
            state <= state_n;

            case (state)
                ST_IDLE: begin
                    busy_o   <= 1'b0;
                    status_o <= 3'b100;
                    notif_intr_o <= 1'b0;
                    error_intr_o <= 1'b0;
                    word_idx <= '0;
                    if (start_sign_i || start_keygen_i || start_verify_i) begin
                        busy_o   <= 1'b1;
                        status_o <= 3'b000;
                        signing_trigger_o  <= start_sign_i;
                        sampling_trigger_o <= message_ready_i;
                    end
                end

                ST_LOAD_ENTROPY,
                ST_LOAD_SIGNRND,
                ST_LOAD_MSG,
                ST_SET_STROBE,
                ST_WRITE_CTRL,
                ST_POLL_STATUS,
                ST_READ_SIGNATURE: begin
                    busy_o <= 1'b1;
                end

                ST_DONE: begin
                    busy_o       <= 1'b0;
                    notif_intr_o <= 1'b1;
                    status_o     <= 3'b010;
                end

                ST_ERROR: begin
                    busy_o       <= 1'b0;
                    error_intr_o <= 1'b1;
                    status_o     <= 3'b001;
                end
            endcase
        end
    end

    // AHB 请求 ready
    assign ahb_ready = hreadyout;

    always_comb begin
        state_n       = state;
        ahb_req       = 1'b0;
        ahb_wr        = 1'b0;
        ahb_addr      = 32'h0;
        ahb_wdata32   = 32'h0;

        case (state)
            ST_IDLE: begin
                if (start_sign_i || start_keygen_i || start_verify_i)
                    state_n = ST_LOAD_ENTROPY;
            end

            ST_LOAD_ENTROPY: begin
                ahb_addr    = ABR_ENTROPY_ADDR[word_idx];
                ahb_wdata32 = entropy_i[word_idx*32 +: 32];
                ahb_req     = 1'b1;
                ahb_wr      = 1'b1;
                if (ahb_ready) begin
                    if (word_idx == 6'd15) begin
                        word_idx = '0;
                        state_n  = ST_LOAD_SIGNRND;
                    end else begin
                        word_idx = word_idx + 1;
                    end
                end
            end

            ST_LOAD_SIGNRND: begin
                ahb_addr    = MLDSA_SIGN_RND_ADDR[word_idx[2:0]];
                ahb_wdata32 = sign_rnd_i[word_idx*32 +: 32];
                ahb_req     = 1'b1;
                ahb_wr      = 1'b1;
                if (ahb_ready) begin
                    if (word_idx == 6'd7) begin
                        word_idx = '0;
                        state_n  = ST_LOAD_MSG;
                    end else begin
                        word_idx = word_idx + 1;
                    end
                end
            end

            ST_LOAD_MSG: begin
                ahb_addr    = MLDSA_MSG_ADDR[word_idx];
                ahb_wdata32 = message_i[word_idx*32 +: 32];
                ahb_req     = 1'b1;
                ahb_wr      = 1'b1;
                if (ahb_ready) begin
                    if (word_idx == 6'd15) begin
                        word_idx = '0;
                        state_n  = ST_SET_STROBE;
                    end else begin
                        word_idx = word_idx + 1;
                    end
                end
            end

            ST_SET_STROBE: begin
                ahb_addr    = MLDSA_MSG_STROBE_ADDR;
                ahb_wdata32 = 32'h0000_000F; // 4 字节全有效
                ahb_req     = 1'b1;
                ahb_wr      = 1'b1;
                if (ahb_ready)
                    state_n = ST_WRITE_CTRL;
            end

            ST_WRITE_CTRL: begin
                ahb_addr    = MLDSA_CTRL_ADDR;
                ahb_wdata32 = {mldsa_ctrl_i[31:4], start_keygen_i, start_sign_i, start_verify_i, 1'b0};
                ahb_req     = 1'b1;
                ahb_wr      = 1'b1;
                ntt_trigger_o = 1'b1;
                if (ahb_ready)
                    state_n = ST_POLL_STATUS;
            end

            ST_POLL_STATUS: begin
                ahb_addr  = MLDSA_STATUS_ADDR;
                ahb_req   = 1'b1;
                if (ahb_ready) begin
                    if (hrdata[1]) begin
                        state_n = ST_READ_SIGNATURE;
                        word_idx = '0;
                    end else if (hrdata[3]) begin
                        state_n = ST_ERROR;
                    end
                end
            end

            ST_READ_SIGNATURE: begin
                ahb_addr  = MLDSA_SIGNATURE_ADDR_BASE + (word_idx * 32'd4);
                ahb_req   = 1'b1;
                if (ahb_ready) begin
                    signature_o[word_idx*32 +: 32] = hrdata[31:0];
                    if (word_idx == SIGNATURE_WORDS-1)
                        state_n = ST_DONE;
                    else
                        word_idx = word_idx + 1;
                end
            end

            ST_DONE: begin
                if (!(start_sign_i || start_keygen_i || start_verify_i))
                    state_n = ST_IDLE;
            end

            ST_ERROR: begin
                if (!(start_sign_i || start_keygen_i || start_verify_i))
                    state_n = ST_IDLE;
            end
        endcase
    end

endmodule