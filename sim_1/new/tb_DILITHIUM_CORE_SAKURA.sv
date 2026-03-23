`timescale 1ns/1ps

module tb_DILITHIUM_CORE_SAKURA;

    // ------------------------------------------
    // 时钟与复位
    // ------------------------------------------
    logic clk;
    logic rst;

    initial begin
        clk = 0;
        forever #5 clk = ~clk;   // 100MHz
    end

    initial begin
        rst = 1;
        #100;
        rst = 0;
    end

    // ------------------------------------------
    // DUT 输入信号
    // ------------------------------------------
    logic [31:0]  mldsa_ctrl_i;
    logic         start_keygen_i;
    logic         start_sign_i;
    logic         start_verify_i;
    logic         message_ready_i;
    logic [511:0] entropy_i;
    logic [511:0] message_i;
    logic [255:0] sign_rnd_i;

    // DUT 输出信号
    logic [511:0] signature_o;
    logic [2:0]   status_o;
    logic         busy_o;
    logic         error_intr_o;
    logic         notif_intr_o;
    logic         signing_trigger_o;
    logic         ntt_trigger_o;
    logic         sampling_trigger_o;

    // ------------------------------------------
    // 例化 DUT
    // ------------------------------------------
    DILITHIUM_CORE_SAKURA #(
        .SIGNATURE_WORDS(16)
    ) dut (
        .clk(clk),
        .rst(rst),

        .mldsa_ctrl_i(mldsa_ctrl_i),
        .start_keygen_i(start_keygen_i),
        .start_sign_i(start_sign_i),
        .start_verify_i(start_verify_i),
        .message_ready_i(message_ready_i),

        .entropy_i(entropy_i),
        .message_i(message_i),
        .sign_rnd_i(sign_rnd_i),
        .signature_o(signature_o),

        .status_o(status_o),
        .busy_o(busy_o),
        .error_intr_o(error_intr_o),
        .notif_intr_o(notif_intr_o),

        .signing_trigger_o(signing_trigger_o),
        .ntt_trigger_o(ntt_trigger_o),
        .sampling_trigger_o(sampling_trigger_o)
    );

    // ------------------------------------------
    // 仿真驱动流程
    // ------------------------------------------
    initial begin
        // 默认值
        mldsa_ctrl_i    = 32'h0000_0000;
        start_keygen_i  = 0;
        start_sign_i    = 0;
        start_verify_i  = 0;
        message_ready_i = 0;
        entropy_i       = 512'h0;
        message_i       = 512'h0;
        sign_rnd_i      = 256'h0;

        // 等待 reset 拉低
        @(negedge rst);
        repeat (10) @(posedge clk);

        // 准备输入数据
        entropy_i = 512'h0123_4567_89ab_cdef_0001_0002_0003_0004_1111_2222_3333_4444_5555_6666_7777_8888;
        message_i = 512'hdead_beef_cafe_feed_1111_1111_2222_2222_3333_3333_4444_4444_5555_5555_6666_6666;
        sign_rnd_i= 256'h9999_aaaa_bbbb_cccc_0000_0000_dead_beef_feed_cafe_1234_5678_9999_abcd_eeee_ffff;

        // 指示 message 已就绪
        message_ready_i = 1'b1;

        // 发起一次签名（start_sign_i = 1）
        @(posedge clk);
        start_sign_i = 1'b1;
        @(posedge clk);
        start_sign_i = 1'b0;
        message_ready_i = 1'b0;

        // 等待 busy -> 1，再等待 notif_intr_o
        wait(busy_o == 1'b1);
        $display("[%0t] DUT busy asserted", $time);
        wait(notif_intr_o == 1'b1 || error_intr_o == 1'b1);

        if (notif_intr_o) begin
            $display("[%0t] Signature generation completed.", $time);
            $display("  status = %b, signature[511:480] = 0x%h", status_o, signature_o[511:480]);
        end else begin
            $display("[%0t] ERROR: error_intr_o asserted!", $time);
        end

        // 等待 DUT 回到 idle
        wait(busy_o == 1'b0);
        repeat (5) @(posedge clk);

        $display("[%0t] Simulation finished.", $time);
        $finish;
    end

endmodule