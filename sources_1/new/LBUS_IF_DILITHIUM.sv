`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2025/11/14 18:00:14
// Design Name: 
// Module Name: LBUS_IF_DILITHIUM
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


module LBUS_IF_DILITHIUM(
    // Local bus
    input logic [15:0]   lbus_a,  // Address
    input logic [15:0]   lbus_di, // Input data  (Controller -> Cryptographic module)
    input logic          lbus_wr, // Assert input data
    input logic          lbus_rd, // Assert output data
    output logic [15:0]  lbus_do, // Output data (Cryptographic module -> Controller)
 
    // 总线输出给模块的数据
    output logic [511:0] message_data,         //由PC输入的消息
    output logic [255:0] sign_rnd_data,       //由PC输入的随机数
    
    //output [127:0] blk_din;
    input logic [255:0]  partial_signature,
    //input [127:0]  blk_dout;
    output logic         blk_drdy,            // 数据就绪，对应开始执行
    input logic          blk_error, blk_done,        
    output logic        blk_rstn,                  //输出到下一模块的rst，在下一模块中0表示复位   
    // Clock and reset
    input logic        clk, rst
    );
        
    reg [1:0]     wr;
    reg           trig_wr;
    wire          ctrl_wr;
    reg [2:0]     ctrl;
    //reg [3:0]     blk_trig;             //为什么将它设置为4位
 
    //------------写入状态获取-----------------------
    always_ff @(posedge clk or posedge rst)
      if (rst) wr <= 2'b00;
      else     wr <= {wr[0],lbus_wr};
    
    always_ff @(posedge clk or posedge rst)
      if (rst)            trig_wr <= 0;
      else if (wr==2'b01) trig_wr <= 1;
      else                trig_wr <= 0;
    
    //读入地址为0002时，读取到的数据为控制位信息
    assign ctrl_wr = (trig_wr & (lbus_a==16'h0002));
    
    
    //通过ctrl信号获取芯片内部执行状态，由PC端进行读取
    always @(posedge clk or posedge rst) 
      if (rst) ctrl <= 3'b000;
      else begin
         if (blk_drdy)       ctrl[0] <= 1;
         else if (blk_done)  ctrl[0] <= 0;          //来自下层模块反馈，表示签名完毕
 
         if (blk_done & blk_error)     ctrl[1] <= 1;           //1表示签名出错
         else                           ctrl[1] <= 0;           //来自下层模块反馈，表示结果有效

         
         ctrl[2] <= ~blk_rstn;                      //rst时，ctrl2为1         
      end
 


    //blk_drdy，表示消息输入完毕.由输入数据的第四位判断. 接收此信号后开始执行签名
    always_ff@(posedge clk or posedge rst)
    begin
        if(rst)             blk_drdy <= 0;
        else if(ctrl_wr)    blk_drdy <= lbus_di[3];     // 0100020008
        else                blk_drdy <= 0;
    end
 

    //在crtl_wr为1的情况下，传输复位信号。
    always_ff @(posedge clk or posedge rst) 
      if (rst)          blk_rstn <= 1;
      else if (ctrl_wr) blk_rstn <= ~lbus_di[2];
      else              blk_rstn <= 1;
    
    //------------------------------------------------
    //通过地址将签名密钥、随机数、待签名消息进行传入。PC中设置的低位数据在芯片中位于高位
    always_ff @(posedge clk or posedge rst) begin
       if (rst) begin          
          message_data <= 512'h0;                   //标量k,共256位，从地址0100开始
          sign_rnd_data <= 256'h0;            //传入的用于签名的48位随机种子，地址从0140开始
       end else if (trig_wr) begin
                    
          //通过相应的地址输入标量k
          if (lbus_a==16'h0100) message_data[511:496] <= lbus_di;
          if (lbus_a==16'h0102) message_data[495:480] <= lbus_di;
          if (lbus_a==16'h0104) message_data[479:464] <= lbus_di;
          if (lbus_a==16'h0106) message_data[463:448] <= lbus_di;
          if (lbus_a==16'h0108) message_data[447:432] <= lbus_di;
          if (lbus_a==16'h010A) message_data[431:406] <= lbus_di;
          if (lbus_a==16'h010C) message_data[405:390] <= lbus_di;
          if (lbus_a==16'h010E) message_data[389:374] <= lbus_di;
          if (lbus_a==16'h0110) message_data[373:358] <= lbus_di;
          if (lbus_a==16'h0112) message_data[357:342] <= lbus_di;
          if (lbus_a==16'h0114) message_data[341:326] <= lbus_di;
          if (lbus_a==16'h0116) message_data[325:310] <= lbus_di;
          if (lbus_a==16'h0118) message_data[309:294] <= lbus_di;
          if (lbus_a==16'h011A) message_data[293:278] <= lbus_di;
          if (lbus_a==16'h011C) message_data[277:262] <= lbus_di;
          if (lbus_a==16'h011E) message_data[261:256] <= lbus_di;
          if (lbus_a == 16'h0120) message_data[255:240] <= lbus_di;
          if (lbus_a == 16'h0122) message_data[239:224] <= lbus_di;
          if (lbus_a == 16'h0124) message_data[223:208] <= lbus_di;
          if (lbus_a == 16'h0126) message_data[207:192] <= lbus_di;
          if (lbus_a == 16'h0128) message_data[191:176] <= lbus_di;
          if (lbus_a == 16'h012A) message_data[175:160] <= lbus_di;
          if (lbus_a == 16'h012C) message_data[159:144] <= lbus_di;
          if (lbus_a == 16'h012E) message_data[143:128] <= lbus_di;
          if (lbus_a == 16'h0130) message_data[127:112] <= lbus_di;
          if (lbus_a == 16'h0132) message_data[111:96] <= lbus_di;
          if (lbus_a == 16'h0134) message_data[95:80] <= lbus_di;
          if (lbus_a == 16'h0136) message_data[79:64] <= lbus_di;
          if (lbus_a == 16'h0138) message_data[63:48] <= lbus_di;
          if (lbus_a == 16'h013A) message_data[47:32] <= lbus_di;
          if (lbus_a == 16'h013C) message_data[31:16] <= lbus_di;
          if (lbus_a == 16'h013E) message_data[15:0] <= lbus_di;
          
          // 通过相应的地址输入点的横坐标
          if (lbus_a == 16'h0150) sign_rnd_data[255:240] <= lbus_di;
          if (lbus_a == 16'h0152) sign_rnd_data[239:224] <= lbus_di;
          if (lbus_a == 16'h0154) sign_rnd_data[223:208] <= lbus_di;
          if (lbus_a == 16'h0156) sign_rnd_data[207:192] <= lbus_di;
          if (lbus_a == 16'h0158) sign_rnd_data[191:176] <= lbus_di;
          if (lbus_a == 16'h015A) sign_rnd_data[175:160] <= lbus_di;
          if (lbus_a == 16'h015C) sign_rnd_data[159:144] <= lbus_di;
          if (lbus_a == 16'h015E) sign_rnd_data[143:128] <= lbus_di;
          if (lbus_a == 16'h0160) sign_rnd_data[127:112] <= lbus_di;
          if (lbus_a == 16'h0162) sign_rnd_data[111:96] <= lbus_di;
          if (lbus_a == 16'h0164) sign_rnd_data[95:80] <= lbus_di;
          if (lbus_a == 16'h0166) sign_rnd_data[79:64] <= lbus_di;
          if (lbus_a == 16'h0168) sign_rnd_data[63:48] <= lbus_di;
          if (lbus_a == 16'h016A) sign_rnd_data[47:32] <= lbus_di;
          if (lbus_a == 16'h016C) sign_rnd_data[31:16] <= lbus_di;
          if (lbus_a == 16'h016E) sign_rnd_data[15:0] <= lbus_di;          
 
       end
    end
                 
    //-----------------向PC输出的数据（签名值r和s）-------------------------
    always_ff @(posedge clk or posedge rst)
      if (rst) 
        lbus_do <= 16'h0;
      else if (~lbus_rd)
        lbus_do <= mux_lbus_do(lbus_a, ctrl);
    
    function  [15:0] mux_lbus_do;
       input [15:0]   lbus_a;
       input [2:0]    ctrl;
       
       case(lbus_a)
         16'h0002: mux_lbus_do = ctrl;
         16'h0174: mux_lbus_do = blk_drdy;
         //输出out_partial_sigout
         16'h0190: mux_lbus_do = partial_signature[255:240];
         16'h0192: mux_lbus_do = partial_signature[239:224];
         16'h0194: mux_lbus_do = partial_signature[223:208];
         16'h0196: mux_lbus_do = partial_signature[207:192];
         16'h0198: mux_lbus_do = partial_signature[191:176];
         16'h019A: mux_lbus_do = partial_signature[175:160];
         16'h019C: mux_lbus_do = partial_signature[159:144];
         16'h019E: mux_lbus_do = partial_signature[143:128];
         16'h01A0: mux_lbus_do = partial_signature[127:112];
         16'h01A2: mux_lbus_do = partial_signature[111:96];
         16'h01A4: mux_lbus_do = partial_signature[95:80];
         16'h01A6: mux_lbus_do = partial_signature[79:64];
         16'h01A8: mux_lbus_do = partial_signature[63:48];
         16'h01AA: mux_lbus_do = partial_signature[47:32];
         16'h01AC: mux_lbus_do = partial_signature[31:16];
         16'h01AE: mux_lbus_do = partial_signature[15:0];

         16'hFFFC: mux_lbus_do = 16'h4702;
         default:  mux_lbus_do = 16'h0000;
       endcase
    endfunction
    
    
    
endmodule
