`timescale 1ns / 1ps

//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2025/11/14 10:00:00
// Design Name: CHIP_SASEBO_DILITHIUM
// Module Name: CHIP_SASEBO_DILITHIUM
// Project Name: Dilithium Signature Accelerator for SAKURA
// Target Devices: SAKURA-GIII Board
// Tool Versions: 
// Description: Complete top-level module for Dilithium ML-DSA-87 on SAKURA board
//              with side-channel analysis support
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////

module CHIP_SASEBO_GIII_DILITHIUM(
    // Local bus for SAKURA-GIII
    input [15:0]  lbus_di_a,
    output [15:0] lbus_do,
    input         lbus_wrn, lbus_rdn,
    input         lbus_clkn, lbus_rstn,
    
    // GPIO and LED for control and status
    output        gpio_startn, gpio_endn, gpio_exec,
    output [9:0]  led
);

    //------------------------------------------------
    // Internal clock and reset
    wire         clk, rst;
    
    // Local bus internal signals
    reg [15:0]   lbus_a, lbus_di;
    
    // Dilithium control and data signals
    wire [511:0] in_message;
    wire [255:0] in_sign_rnd;
    wire [255:0] out_partial_signature;        // ��ǩ����c����32�ֽ��������ģ��ǩ������ĵ�32�ֽ�
    
    wire         busy_o;
    wire         sign_done;         // ǩ�����?
    wire         sign_error;
    
     wire         blk_vld, blk_drdy;
     wire         blk_rstn;
     wire trigger;        //0 -> 1,�����źţ� 2019.12.2 ��trigger����Ϊ�����˿�ʼִ�е��ź�   
    
     assign led[0] = rst;
     assign led[1] = lbus_rstn;
     assign led[2] = 1'b0;
     assign led[3] = blk_rstn;
     assign led[4] = 1'b0;
     assign led[5] = blk_drdy;
     assign led[6] = blk_vld;
     assign led[7] = 1'b0;
     assign led[8] = sign_done;
     assign led[9] = 0;
    
    // Local bus interface processing
    always @(posedge clk) begin
        if (lbus_wrn) lbus_a  <= lbus_di_a;
        if (~lbus_wrn) lbus_di <= lbus_di_a;
    end
    
     assign gpio_startn = trigger;             //�½��ش����ӿڣ���rst_pd��0 -> 1; gpio_startn��1 -> 0������ʾ��ʼִ��
     assign gpio_endn   = 1'b0; //~blk_dvld;
     assign gpio_exec   = 1'b0; //blk_busy;


    // ǩ������ģ�飬�������룬ִ��ǩ����������
    dilithium_sign_top sign(.clk(clk), .rst_b(blk_rstn), .sign_start(blk_drdy), .msg_in(in_message),
    .sign_rnd_in(in_sign_rnd), .error_code(), .sign_done(sign_done), .sign_error(sign_error), .signature_out(),
    .partial_sigout(out_partial_signature), .busy(busy_o)
    `ifdef RV_FPGA_SCA
    , .INTT_trigger(trigger)
    `endif);
    
    
    //------------------------------------------------
    // Clock and reset management
    MK_CLKRST mk_clkrst (
        .clkin(lbus_clkn),
        .rstnin(lbus_rstn),
        .clk(clk),
        .rst(rst)
    );
    
    //------------------------------------------------

    
    //------------------------------------------------
    // Dilithium Local Bus Interface
    LBUS_IF_DILITHIUM lbus_if_dilithium (
        // Local bus interface
        .lbus_a(lbus_a),
        .lbus_di(lbus_di),
        .lbus_do(lbus_do),
        .lbus_wr(lbus_wrn),
        .lbus_rd(lbus_rdn),
        
        // Dilithium data and control
        .message_data(in_message),
        .sign_rnd_data(in_sign_rnd),
        
        .partial_signature(out_partial_signature),
        
        .blk_drdy(blk_drdy), .blk_error(sign_error), .blk_done(sign_done), .blk_rstn(blk_rstn),

        
        .clk(clk),
        .rst(rst)
    );
    
    
    //------------------------------------------------

   

endmodule

    //================================================ MK_CLKRST
    module MK_CLKRST (clkin, rstnin, clk, rst);
    //synthesis attribute keep_hierarchy of MK_CLKRST is no;
    
    //------------------------------------------------
    input  clkin, rstnin;
    output clk, rst;
    
    //------------------------------------------------
    wire   refclk;
    //   wire   clk_dcm, locked;
    
    //------------------------------------------------ clock
    IBUFG u10 (.I(clkin), .O(refclk)); 
    
    /*
    DCM_BASE u11 (.CLKIN(refclk), .CLKFB(clk), .RST(~rstnin),
                  .CLK0(clk_dcm),     .CLKDV(),
                  .CLK90(), .CLK180(), .CLK270(),
                  .CLK2X(), .CLK2X180(), .CLKFX(), .CLKFX180(),
                  .LOCKED(locked));
    BUFG  u12 (.I(clk_dcm),   .O(clk));
    */
    
    BUFG  u12 (.I(refclk),   .O(clk));
    
    //------------------------------------------------ reset
    MK_RST u20 (.locked(rstnin), .clk(clk), .rst(rst));
    endmodule // MK_CLKRST
    
    
    
    //================================================ MK_RST
    module MK_RST (locked, clk, rst);
    //synthesis attribute keep_hierarchy of MK_RST is no;
    
    //------------------------------------------------
    input  locked, clk;
    output rst;
    
    //------------------------------------------------
    reg [15:0] cnt;
    
    //------------------------------------------------
    always @(posedge clk or negedge locked) 
      if (~locked)    cnt <= 16'h0;
      else if (~&cnt) cnt <= cnt + 16'h1;
    
    assign rst = ~&cnt;

endmodule
