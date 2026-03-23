`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2025/11/25 14:34:31
// Design Name: 
// Module Name: dilithium_sign_top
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
// Simplified DILITHIUM signing top-level module
// Provides a clean interface for signing operations
module dilithium_sign_top
  #(
    parameter MASKING_EN = 0,       // Masking enable
    parameter SRAM_LATENCY = 1,         // SRAM read latency in cycles
    parameter AHB_ADDR_WIDTH = 32,      // AHB address bus width
    parameter AHB_DATA_WIDTH = 32,      // AHB data bus width (32 bits for compatibility with testbench)
    parameter CLIENT_DATA_WIDTH = 32    // Client data width
  )
  (
    // Clock and reset
    input logic clk,
    input logic rst_b,

    // Input interface
    input logic sign_start,             // Sign start signal (active high)
    input logic [511:0] msg_in,         // Message to sign (512 bits)
    input logic [255:0] sign_rnd_in,    // Random number for signing (256 bits)
    // Fixed private key is now internally defined as fixed_priv_key
    // Error code output - provides detailed error information
    output logic [15:0] error_code, // Error code output (0: no error)

    `ifdef RV_FPGA_SCA
      output wire NTT_trigger,
      output wire PWM_trigger,
      output wire PWA_trigger,
      output wire INTT_trigger,
    `endif
    
    // Output interface
    output logic sign_done,             // Sign done signal (active high)
    output logic sign_error,            // Sign error signal (active high)
    output logic [37023:0] signature_out, // Signature result (1157*32=37024 bits)
    output logic [255:0] partial_sigout,
    output logic busy                   // Module busy signal (active high)
    
  );

  // Internal signal definitions
  logic [39167:0] fixed_priv_key;  // Fixed private key (1224*32=39168 bits)
  logic [AHB_ADDR_WIDTH-1:0] haddr_i;    // AHB address bus
  logic [AHB_DATA_WIDTH-1:0] hwdata_i;   // AHB write data bus
  logic hsel_i;                          // AHB select signal
  logic hwrite_i;                        // AHB write enable
  logic hready_i;                        // AHB host ready
  logic [1:0] htrans_i;                  // AHB transfer type
  logic [2:0] hsize_i;                   // AHB transfer size

  logic hresp_o;                         // AHB response
  logic hreadyout_o;                     // AHB slave ready
  logic [AHB_DATA_WIDTH-1:0] hrdata_o;   // AHB read data bus

  logic error_intr;                      // Error interrupt
  logic notif_intr;                      // Notification interrupt
  
  // Error handling signals
  logic transfer_error;                  // AHB transfer error

  // Internal state machine definition
  typedef enum logic [3:0] {
    IDLE = 4'b0000,
    WRITE_MSG = 4'b0001,
    WRITE_RND = 4'b0010,
    WRITE_PRIV_KEY = 4'b0011,
    START_SIGN = 4'b0100,
    WAIT_SIGN = 4'b0101,
    START_READ_SIGNATURE = 4'b1000,
    READ_SIGNATURE = 4'b0110,
    READ_SIGNATURE_WAIT = 4'b1110, // 添加等待状态处理SRAM延迟
    DONE = 4'b0111
  } state_e;

  state_e current_state, next_state;
  logic [10:0] reg_addr_counter;          // Register address counter
  logic [10:0] sig_addr_counter;         // Signature address counter

  // AHB bus configuration
  assign hsel_i = (current_state != IDLE && current_state != DONE) ? 1'b1 : 1'b0;  // 设备选择信号
  assign hwrite_i = (current_state == WRITE_MSG || current_state == WRITE_RND ||      // 写使能信号
                     current_state == WRITE_PRIV_KEY || current_state == START_SIGN) ? 1'b1 : 1'b0;
  assign htrans_i = (hsel_i && hreadyout_o) ? 2'b10 : 2'b00; // Non-sequential transfer
  assign hsize_i = 3'b010; // 32-bit transfer (8 bytes)
  assign hready_i = 1'b1;  // Assume host is always ready

  assign partial_sigout = signature_out[255:0];

  // 赋值私钥
  always_ff @(posedge clk or negedge rst_b) begin
    if (!rst_b) begin
      fixed_priv_key[0*32+:32] <= 32'h8ebf74e5;
      fixed_priv_key[1*32+:32] <= 32'hfb949a2b;
      fixed_priv_key[2*32+:32] <= 32'h6edc06ee;
      fixed_priv_key[3*32+:32] <= 32'hd9db8040;
      fixed_priv_key[4*32+:32] <= 32'h726035dc;
      fixed_priv_key[5*32+:32] <= 32'he5334f07;
      fixed_priv_key[6*32+:32] <= 32'h7632aacf;
      fixed_priv_key[7*32+:32] <= 32'h4accff69;
      fixed_priv_key[8*32+:32] <= 32'h948f0d79;
      fixed_priv_key[9*32+:32] <= 32'h664a0ef7;
      fixed_priv_key[10*32+:32] <= 32'h7b24aa88;
      fixed_priv_key[11*32+:32] <= 32'h1645f74f;
      fixed_priv_key[12*32+:32] <= 32'ha7549b4b;
      fixed_priv_key[13*32+:32] <= 32'hddfd0aca;
      fixed_priv_key[14*32+:32] <= 32'ha258b1e2;
      fixed_priv_key[15*32+:32] <= 32'hb0b67212;
      fixed_priv_key[16*32+:32] <= 32'h8d5a8048;
      fixed_priv_key[17*32+:32] <= 32'h9a35d3ff;
      fixed_priv_key[18*32+:32] <= 32'h87e5b211;
      fixed_priv_key[19*32+:32] <= 32'ha80be11b;
      fixed_priv_key[20*32+:32] <= 32'h01fff400;
      fixed_priv_key[21*32+:32] <= 32'hbdd9ff5e;
      fixed_priv_key[22*32+:32] <= 32'he50e3db9;
      fixed_priv_key[23*32+:32] <= 32'h794bd1c7;
      fixed_priv_key[24*32+:32] <= 32'h95de7c34;
      fixed_priv_key[25*32+:32] <= 32'h6f790229;
      fixed_priv_key[26*32+:32] <= 32'h0d7ca832;
      fixed_priv_key[27*32+:32] <= 32'h8a4cbddd;
      fixed_priv_key[28*32+:32] <= 32'h7936705a;
      fixed_priv_key[29*32+:32] <= 32'h2436fdf5;
      fixed_priv_key[30*32+:32] <= 32'h78f2c739;
      fixed_priv_key[31*32+:32] <= 32'hca1ebae0;
      fixed_priv_key[32*32+:32] <= 32'hcb421200;
      fixed_priv_key[33*32+:32] <= 32'hc2614510;
      fixed_priv_key[34*32+:32] <= 32'h0e38cb69;
      fixed_priv_key[35*32+:32] <= 32'hdb009451;
      fixed_priv_key[36*32+:32] <= 32'h32c85040;
      fixed_priv_key[37*32+:32] <= 32'h41480808;
      fixed_priv_key[38*32+:32] <= 32'h028e04e0;
      fixed_priv_key[39*32+:32] <= 32'hc4442086;
      fixed_priv_key[40*32+:32] <= 32'h24c1102d;
      fixed_priv_key[41*32+:32] <= 32'hc0020424;
      fixed_priv_key[42*32+:32] <= 32'h86914d00;
      fixed_priv_key[43*32+:32] <= 32'h8c492244;
      fixed_priv_key[44*32+:32] <= 32'h0811224b;
      fixed_priv_key[45*32+:32] <= 32'h420a2613;
      fixed_priv_key[46*32+:32] <= 32'h3216da0a;
      fixed_priv_key[47*32+:32] <= 32'h83460904;
      fixed_priv_key[48*32+:32] <= 32'hb71b4088;
      fixed_priv_key[49*32+:32] <= 32'h02229005;
      fixed_priv_key[50*32+:32] <= 32'hdb31b424;
      fixed_priv_key[51*32+:32] <= 32'h98d42114;
      fixed_priv_key[52*32+:32] <= 32'h61b69810;
      fixed_priv_key[53*32+:32] <= 32'h0024110c;
      fixed_priv_key[54*32+:32] <= 32'h13084045;
      fixed_priv_key[55*32+:32] <= 32'h8a12612d;
      fixed_priv_key[56*32+:32] <= 32'h14722408;
      fixed_priv_key[57*32+:32] <= 32'h141841a1;
      fixed_priv_key[58*32+:32] <= 32'h2d231002;
      fixed_priv_key[59*32+:32] <= 32'h9c60c90a;
      fixed_priv_key[60*32+:32] <= 32'h04940d14;
      fixed_priv_key[61*32+:32] <= 32'h0946da10;
      fixed_priv_key[62*32+:32] <= 32'h4c460698;
      fixed_priv_key[63*32+:32] <= 32'hc6181232;
      fixed_priv_key[64*32+:32] <= 32'h6d86230d;
      fixed_priv_key[65*32+:32] <= 32'h0028b819;
      fixed_priv_key[66*32+:32] <= 32'h120c5096;
      fixed_priv_key[67*32+:32] <= 32'h91860120;
      fixed_priv_key[68*32+:32] <= 32'ha191b800;
      fixed_priv_key[69*32+:32] <= 32'h491c0146;
      fixed_priv_key[70*32+:32] <= 32'h9206a082;
      fixed_priv_key[71*32+:32] <= 32'ha4863048;
      fixed_priv_key[72*32+:32] <= 32'h90184832;
      fixed_priv_key[73*32+:32] <= 32'h8cb2c081;
      fixed_priv_key[74*32+:32] <= 32'h52260249;
      fixed_priv_key[75*32+:32] <= 32'h108a2924;
      fixed_priv_key[76*32+:32] <= 32'h5230d371;
      fixed_priv_key[77*32+:32] <= 32'h89649619;
      fixed_priv_key[78*32+:32] <= 32'h12a04546;
      fixed_priv_key[79*32+:32] <= 32'h25946032;
      fixed_priv_key[80*32+:32] <= 32'h1a284501;
      fixed_priv_key[81*32+:32] <= 32'h44e34d92;
      fixed_priv_key[82*32+:32] <= 32'h29a2490c;
      fixed_priv_key[83*32+:32] <= 32'h1b0c82a4;
      fixed_priv_key[84*32+:32] <= 32'ha0882808;
      fixed_priv_key[85*32+:32] <= 32'h4db4e308;
      fixed_priv_key[86*32+:32] <= 32'h8801b700;
      fixed_priv_key[87*32+:32] <= 32'hc4d18cb0;
      fixed_priv_key[88*32+:32] <= 32'h0040938c;
      fixed_priv_key[89*32+:32] <= 32'h2362084a;
      fixed_priv_key[90*32+:32] <= 32'h231b48b8;
      fixed_priv_key[91*32+:32] <= 32'h8447012d;
      fixed_priv_key[92*32+:32] <= 32'h54493898;
      fixed_priv_key[93*32+:32] <= 32'h39042022;
      fixed_priv_key[94*32+:32] <= 32'h65b92291;
      fixed_priv_key[95*32+:32] <= 32'h4906348b;
      fixed_priv_key[96*32+:32] <= 32'h271b0118;
      fixed_priv_key[97*32+:32] <= 32'h80169486;
      fixed_priv_key[98*32+:32] <= 32'h18810694;
      fixed_priv_key[99*32+:32] <= 32'ha65c6142;
      fixed_priv_key[100*32+:32] <= 32'h88052328;
      fixed_priv_key[101*32+:32] <= 32'h218c26dc;
      fixed_priv_key[102*32+:32] <= 32'h34c84840;
      fixed_priv_key[103*32+:32] <= 32'h2e29030a;
      fixed_priv_key[104*32+:32] <= 32'h131242c9;
      fixed_priv_key[105*32+:32] <= 32'h06e06036;
      fixed_priv_key[106*32+:32] <= 32'h61260482;
      fixed_priv_key[107*32+:32] <= 32'h238a484b;
      fixed_priv_key[108*32+:32] <= 32'h00047001;
      fixed_priv_key[109*32+:32] <= 32'h01c68b50;
      fixed_priv_key[110*32+:32] <= 32'h0c6c1854;
      fixed_priv_key[111*32+:32] <= 32'h968a6c08;
      fixed_priv_key[112*32+:32] <= 32'h20192045;
      fixed_priv_key[113*32+:32] <= 32'h92908110;
      fixed_priv_key[114*32+:32] <= 32'h34112d06;
      fixed_priv_key[115*32+:32] <= 32'h04971389;
      fixed_priv_key[116*32+:32] <= 32'h62453321;
      fixed_priv_key[117*32+:32] <= 32'h34444a38;
      fixed_priv_key[118*32+:32] <= 32'h4245026e;
      fixed_priv_key[119*32+:32] <= 32'h9a263802;
      fixed_priv_key[120*32+:32] <= 32'h28d320b6;
      fixed_priv_key[121*32+:32] <= 32'h4a16db71;
      fixed_priv_key[122*32+:32] <= 32'h1848b11c;
      fixed_priv_key[123*32+:32] <= 32'h31020201;
      fixed_priv_key[124*32+:32] <= 32'h2808848e;
      fixed_priv_key[125*32+:32] <= 32'h8011004c;
      fixed_priv_key[126*32+:32] <= 32'h90d21104;
      fixed_priv_key[127*32+:32] <= 32'h4c44a104;
      fixed_priv_key[128*32+:32] <= 32'h1b0e24ca;
      fixed_priv_key[129*32+:32] <= 32'h14a36634;
      fixed_priv_key[130*32+:32] <= 32'h71c60142;
      fixed_priv_key[131*32+:32] <= 32'h91911908;
      fixed_priv_key[132*32+:32] <= 32'h111091a8;
      fixed_priv_key[133*32+:32] <= 32'h31b29a70;
      fixed_priv_key[134*32+:32] <= 32'h9b20b302;
      fixed_priv_key[135*32+:32] <= 32'h91008486;
      fixed_priv_key[136*32+:32] <= 32'h0a350304;
      fixed_priv_key[137*32+:32] <= 32'hc0282018;
      fixed_priv_key[138*32+:32] <= 32'h38842918;
      fixed_priv_key[139*32+:32] <= 32'h0138c924;
      fixed_priv_key[140*32+:32] <= 32'ha4900283;
      fixed_priv_key[141*32+:32] <= 32'h22d36628;
      fixed_priv_key[142*32+:32] <= 32'h6122012a;
      fixed_priv_key[143*32+:32] <= 32'h1b4c1263;
      fixed_priv_key[144*32+:32] <= 32'h240821a1;
      fixed_priv_key[145*32+:32] <= 32'h09129a8c;
      fixed_priv_key[146*32+:32] <= 32'h0c51851a;
      fixed_priv_key[147*32+:32] <= 32'h344b4a38;
      fixed_priv_key[148*32+:32] <= 32'h50a8900c;
      fixed_priv_key[149*32+:32] <= 32'h93894324;
      fixed_priv_key[150*32+:32] <= 32'ha11a2420;
      fixed_priv_key[151*32+:32] <= 32'h44a6e440;
      fixed_priv_key[152*32+:32] <= 32'he1012891;
      fixed_priv_key[153*32+:32] <= 32'h10902d10;
      fixed_priv_key[154*32+:32] <= 32'h21c0018d;
      fixed_priv_key[155*32+:32] <= 32'hc22a2098;
      fixed_priv_key[156*32+:32] <= 32'h42143098;
      fixed_priv_key[157*32+:32] <= 32'h28a80111;
      fixed_priv_key[158*32+:32] <= 32'h09404218;
      fixed_priv_key[159*32+:32] <= 32'h030489c5;
      fixed_priv_key[160*32+:32] <= 32'h30806466;
      fixed_priv_key[161*32+:32] <= 32'h8089b8c9;
      fixed_priv_key[162*32+:32] <= 32'ha8c28186;
      fixed_priv_key[163*32+:32] <= 32'h30385465;
      fixed_priv_key[164*32+:32] <= 32'h0848c8cb;
      fixed_priv_key[165*32+:32] <= 32'h300a8da3;
      fixed_priv_key[166*32+:32] <= 32'h64b60c21;
      fixed_priv_key[167*32+:32] <= 32'he131845c;
      fixed_priv_key[168*32+:32] <= 32'h24903142;
      fixed_priv_key[169*32+:32] <= 32'h9190106d;
      fixed_priv_key[170*32+:32] <= 32'he10926e0;
      fixed_priv_key[171*32+:32] <= 32'ha0638a34;
      fixed_priv_key[172*32+:32] <= 32'h6026e100;
      fixed_priv_key[173*32+:32] <= 32'he128a249;
      fixed_priv_key[174*32+:32] <= 32'hb6d151c2;
      fixed_priv_key[175*32+:32] <= 32'h41024330;
      fixed_priv_key[176*32+:32] <= 32'h59093222;
      fixed_priv_key[177*32+:32] <= 32'h90538836;
      fixed_priv_key[178*32+:32] <= 32'h24870924;
      fixed_priv_key[179*32+:32] <= 32'h5010a0e1;
      fixed_priv_key[180*32+:32] <= 32'h22622414;
      fixed_priv_key[181*32+:32] <= 32'h41192211;
      fixed_priv_key[182*32+:32] <= 32'hca2932e1;
      fixed_priv_key[183*32+:32] <= 32'h886430a2;
      fixed_priv_key[184*32+:32] <= 32'h71b31224;
      fixed_priv_key[185*32+:32] <= 32'h92492119;
      fixed_priv_key[186*32+:32] <= 32'h18c22d42;
      fixed_priv_key[187*32+:32] <= 32'h0ca0d02d;
      fixed_priv_key[188*32+:32] <= 32'hc04132a3;
      fixed_priv_key[189*32+:32] <= 32'h95028e38;
      fixed_priv_key[190*32+:32] <= 32'h44189001;
      fixed_priv_key[191*32+:32] <= 32'h4b289043;
      fixed_priv_key[192*32+:32] <= 32'h262144c8;
      fixed_priv_key[193*32+:32] <= 32'h2980ca20;
      fixed_priv_key[194*32+:32] <= 32'h0969901a;
      fixed_priv_key[195*32+:32] <= 32'h48c00c24;
      fixed_priv_key[196*32+:32] <= 32'h28b1134c;
      fixed_priv_key[197*32+:32] <= 32'h445110a3;
      fixed_priv_key[198*32+:32] <= 32'h44e149a8;
      fixed_priv_key[199*32+:32] <= 32'h20b6e030;
      fixed_priv_key[200*32+:32] <= 32'h030c1488;
      fixed_priv_key[201*32+:32] <= 32'h325100a3;
      fixed_priv_key[202*32+:32] <= 32'h51249b62;
      fixed_priv_key[203*32+:32] <= 32'h993026a1;
      fixed_priv_key[204*32+:32] <= 32'h87000546;
      fixed_priv_key[205*32+:32] <= 32'h21a48a8c;
      fixed_priv_key[206*32+:32] <= 32'hdc21a91a;
      fixed_priv_key[207*32+:32] <= 32'hc10a11b6;
      fixed_priv_key[208*32+:32] <= 32'h64c01210;
      fixed_priv_key[209*32+:32] <= 32'h0b8e42e0;
      fixed_priv_key[210*32+:32] <= 32'h41114831;
      fixed_priv_key[211*32+:32] <= 32'h09971b08;
      fixed_priv_key[212*32+:32] <= 32'h8a2d4862;
      fixed_priv_key[213*32+:32] <= 32'h04232d90;
      fixed_priv_key[214*32+:32] <= 32'h9106db0d;
      fixed_priv_key[215*32+:32] <= 32'h13844718;
      fixed_priv_key[216*32+:32] <= 32'h34a04200;
      fixed_priv_key[217*32+:32] <= 32'h66142084;
      fixed_priv_key[218*32+:32] <= 32'ha30d961a;
      fixed_priv_key[219*32+:32] <= 32'hc5044d30;
      fixed_priv_key[220*32+:32] <= 32'h69a70889;
      fixed_priv_key[221*32+:32] <= 32'h4c644302;
      fixed_priv_key[222*32+:32] <= 32'hc41b44a8;
      fixed_priv_key[223*32+:32] <= 32'h84009361;
      fixed_priv_key[224*32+:32] <= 32'ha19230ca;
      fixed_priv_key[225*32+:32] <= 32'h26434922;
      fixed_priv_key[226*32+:32] <= 32'h31362102;
      fixed_priv_key[227*32+:32] <= 32'ha10c1423;
      fixed_priv_key[228*32+:32] <= 32'ha20969a4;
      fixed_priv_key[229*32+:32] <= 32'h0532cb80;
      fixed_priv_key[230*32+:32] <= 32'h894c88a4;
      fixed_priv_key[231*32+:32] <= 32'h024c0926;
      fixed_priv_key[232*32+:32] <= 32'h49b29a62;
      fixed_priv_key[233*32+:32] <= 32'h1209800a;
      fixed_priv_key[234*32+:32] <= 32'hc1002615;
      fixed_priv_key[235*32+:32] <= 32'h60930465;
      fixed_priv_key[236*32+:32] <= 32'h0b4d464a;
      fixed_priv_key[237*32+:32] <= 32'h08980cc8;
      fixed_priv_key[238*32+:32] <= 32'h25c4102d;
      fixed_priv_key[239*32+:32] <= 32'h4080c2c9;
      fixed_priv_key[240*32+:32] <= 32'h34538a24;
      fixed_priv_key[241*32+:32] <= 32'h0c490142;
      fixed_priv_key[242*32+:32] <= 32'h6100889a;
      fixed_priv_key[243*32+:32] <= 32'h19108c14;
      fixed_priv_key[244*32+:32] <= 32'h6d940809;
      fixed_priv_key[245*32+:32] <= 32'hd4703883;
      fixed_priv_key[246*32+:32] <= 32'ha7182534;
      fixed_priv_key[247*32+:32] <= 32'h01860c25;
      fixed_priv_key[248*32+:32] <= 32'h4b911304;
      fixed_priv_key[249*32+:32] <= 32'h92048630;
      fixed_priv_key[250*32+:32] <= 32'h00430990;
      fixed_priv_key[251*32+:32] <= 32'h226d44e1;
      fixed_priv_key[252*32+:32] <= 32'h44d94539;
      fixed_priv_key[253*32+:32] <= 32'h50885a2c;
      fixed_priv_key[254*32+:32] <= 32'h19241654;
      fixed_priv_key[255*32+:32] <= 32'ha8536e09;
      fixed_priv_key[256*32+:32] <= 32'h26060271;
      fixed_priv_key[257*32+:32] <= 32'h4c0c9090;
      fixed_priv_key[258*32+:32] <= 32'h38a47012;
      fixed_priv_key[259*32+:32] <= 32'h81185201;
      fixed_priv_key[260*32+:32] <= 32'hd18a14da;
      fixed_priv_key[261*32+:32] <= 32'h204028a4;
      fixed_priv_key[262*32+:32] <= 32'h8900a04a;
      fixed_priv_key[263*32+:32] <= 32'h5c31b283;
      fixed_priv_key[264*32+:32] <= 32'h002449a8;
      fixed_priv_key[265*32+:32] <= 32'h10866189;
      fixed_priv_key[266*32+:32] <= 32'h584222cb;
      fixed_priv_key[267*32+:32] <= 32'h80490846;
      fixed_priv_key[268*32+:32] <= 32'h9018d98d;
      fixed_priv_key[269*32+:32] <= 32'h1b9018e4;
      fixed_priv_key[270*32+:32] <= 32'hc8182198;
      fixed_priv_key[271*32+:32] <= 32'h4806d98d;
      fixed_priv_key[272*32+:32] <= 32'h0a2d9491;
      fixed_priv_key[273*32+:32] <= 32'h02988184;
      fixed_priv_key[274*32+:32] <= 32'h00c01b2c;
      fixed_priv_key[275*32+:32] <= 32'he240a409;
      fixed_priv_key[276*32+:32] <= 32'h824208a8;
      fixed_priv_key[277*32+:32] <= 32'h90b45385;
      fixed_priv_key[278*32+:32] <= 32'h12614110;
      fixed_priv_key[279*32+:32] <= 32'h92922421;
      fixed_priv_key[280*32+:32] <= 32'h11051a45;
      fixed_priv_key[281*32+:32] <= 32'h24202919;
      fixed_priv_key[282*32+:32] <= 32'hc6c36485;
      fixed_priv_key[283*32+:32] <= 32'h4429194c;
      fixed_priv_key[284*32+:32] <= 32'h1108900a;
      fixed_priv_key[285*32+:32] <= 32'h86003236;
      fixed_priv_key[286*32+:32] <= 32'h82311b31;
      fixed_priv_key[287*32+:32] <= 32'h010c4259;
      fixed_priv_key[288*32+:32] <= 32'hb90225c8;
      fixed_priv_key[289*32+:32] <= 32'h68288908;
      fixed_priv_key[290*32+:32] <= 32'h99892112;
      fixed_priv_key[291*32+:32] <= 32'h966444c4;
      fixed_priv_key[292*32+:32] <= 32'h88961308;
      fixed_priv_key[293*32+:32] <= 32'h1a2dc923;
      fixed_priv_key[294*32+:32] <= 32'h82e24199;
      fixed_priv_key[295*32+:32] <= 32'h31a86105;
      fixed_priv_key[296*32+:32] <= 32'ha1091502;
      fixed_priv_key[297*32+:32] <= 32'h34842d10;
      fixed_priv_key[298*32+:32] <= 32'h64485a61;
      fixed_priv_key[299*32+:32] <= 32'h201202a0;
      fixed_priv_key[300*32+:32] <= 32'h84e30843;
      fixed_priv_key[301*32+:32] <= 32'h8d18406c;
      fixed_priv_key[302*32+:32] <= 32'h93304851;
      fixed_priv_key[303*32+:32] <= 32'ha7116502;
      fixed_priv_key[304*32+:32] <= 32'h42151a90;
      fixed_priv_key[305*32+:32] <= 32'h0a313642;
      fixed_priv_key[306*32+:32] <= 32'h180b6019;
      fixed_priv_key[307*32+:32] <= 32'h29285c6a;
      fixed_priv_key[308*32+:32] <= 32'h82808000;
      fixed_priv_key[309*32+:32] <= 32'ha30088b0;
      fixed_priv_key[310*32+:32] <= 32'h71046150;
      fixed_priv_key[311*32+:32] <= 32'h0a309910;
      fixed_priv_key[312*32+:32] <= 32'h088a6982;
      fixed_priv_key[313*32+:32] <= 32'h61a61c46;
      fixed_priv_key[314*32+:32] <= 32'h1c904681;
      fixed_priv_key[315*32+:32] <= 32'h248b5089;
      fixed_priv_key[316*32+:32] <= 32'h41a28a51;
      fixed_priv_key[317*32+:32] <= 32'h5942480b;
      fixed_priv_key[318*32+:32] <= 32'h14d22234;
      fixed_priv_key[319*32+:32] <= 32'h00380072;
      fixed_priv_key[320*32+:32] <= 32'h8a010722;
      fixed_priv_key[321*32+:32] <= 32'hc8418db0;
      fixed_priv_key[322*32+:32] <= 32'h0ca71031;
      fixed_priv_key[323*32+:32] <= 32'he20a0914;
      fixed_priv_key[324*32+:32] <= 32'h46408d30;
      fixed_priv_key[325*32+:32] <= 32'h6408c84d;
      fixed_priv_key[326*32+:32] <= 32'h53601098;
      fixed_priv_key[327*32+:32] <= 32'h90a38406;
      fixed_priv_key[328*32+:32] <= 32'h4a29086d;
      fixed_priv_key[329*32+:32] <= 32'h9840a41a;
      fixed_priv_key[330*32+:32] <= 32'h32cc2906;
      fixed_priv_key[331*32+:32] <= 32'h6c38600a;
      fixed_priv_key[332*32+:32] <= 32'h2361449a;
      fixed_priv_key[333*32+:32] <= 32'h10242a38;
      fixed_priv_key[334*32+:32] <= 32'h2e11184e;
      fixed_priv_key[335*32+:32] <= 32'h0b409301;
      fixed_priv_key[336*32+:32] <= 32'h92628529;
      fixed_priv_key[337*32+:32] <= 32'h81b8c030;
      fixed_priv_key[338*32+:32] <= 32'h0a24301b;
      fixed_priv_key[339*32+:32] <= 32'hb8810d09;
      fixed_priv_key[340*32+:32] <= 32'h68b24010;
      fixed_priv_key[341*32+:32] <= 32'hc36e0859;
      fixed_priv_key[342*32+:32] <= 32'hc4cb6214;
      fixed_priv_key[343*32+:32] <= 32'h4636d130;
      fixed_priv_key[344*32+:32] <= 32'h51663254;
      fixed_priv_key[345*32+:32] <= 32'h32a42d80;
      fixed_priv_key[346*32+:32] <= 32'h88c6d940;
      fixed_priv_key[347*32+:32] <= 32'h9450b823;
      fixed_priv_key[348*32+:32] <= 32'h22981224;
      fixed_priv_key[349*32+:32] <= 32'h66188a50;
      fixed_priv_key[350*32+:32] <= 32'h4946269a;
      fixed_priv_key[351*32+:32] <= 32'h85020116;
      fixed_priv_key[352*32+:32] <= 32'h8d204189;
      fixed_priv_key[353*32+:32] <= 32'h982db420;
      fixed_priv_key[354*32+:32] <= 32'h28020546;
      fixed_priv_key[355*32+:32] <= 32'h2c98e490;
      fixed_priv_key[356*32+:32] <= 32'h044840d3;
      fixed_priv_key[357*32+:32] <= 32'hc6912486;
      fixed_priv_key[358*32+:32] <= 32'h44184a6c;
      fixed_priv_key[359*32+:32] <= 32'h10820810;
      fixed_priv_key[360*32+:32] <= 32'h20584416;
      fixed_priv_key[361*32+:32] <= 32'h60a0c106;
      fixed_priv_key[362*32+:32] <= 32'h1c71360b;
      fixed_priv_key[363*32+:32] <= 32'h340c2489;
      fixed_priv_key[364*32+:32] <= 32'h68b31102;
      fixed_priv_key[365*32+:32] <= 32'he38c289a;
      fixed_priv_key[366*32+:32] <= 32'h452221b4;
      fixed_priv_key[367*32+:32] <= 32'h10340801;
      fixed_priv_key[368*32+:32] <= 32'h2131830c;
      fixed_priv_key[369*32+:32] <= 32'h04012a03;
      fixed_priv_key[370*32+:32] <= 32'h08a01930;
      fixed_priv_key[371*32+:32] <= 32'he32c825b;
      fixed_priv_key[372*32+:32] <= 32'h26a30122;
      fixed_priv_key[373*32+:32] <= 32'h4a386086;
      fixed_priv_key[374*32+:32] <= 32'h83321010;
      fixed_priv_key[375*32+:32] <= 32'h170271b8;
      fixed_priv_key[376*32+:32] <= 32'h70364c2c;
      fixed_priv_key[377*32+:32] <= 32'h08040521;
      fixed_priv_key[378*32+:32] <= 32'h945c0c85;
      fixed_priv_key[379*32+:32] <= 32'h84180140;
      fixed_priv_key[380*32+:32] <= 32'hd861c40c;
      fixed_priv_key[381*32+:32] <= 32'hb2124d02;
      fixed_priv_key[382*32+:32] <= 32'h0e401245;
      fixed_priv_key[383*32+:32] <= 32'h4a40841b;
      fixed_priv_key[384*32+:32] <= 32'h18232c40;
      fixed_priv_key[385*32+:32] <= 32'h65840412;
      fixed_priv_key[386*32+:32] <= 32'h54611500;
      fixed_priv_key[387*32+:32] <= 32'h19147110;
      fixed_priv_key[388*32+:32] <= 32'h81b84881;
      fixed_priv_key[389*32+:32] <= 32'h4344a058;
      fixed_priv_key[390*32+:32] <= 32'h82098182;
      fixed_priv_key[391*32+:32] <= 32'h61a80931;
      fixed_priv_key[392*32+:32] <= 32'hba31212a;
      fixed_priv_key[393*32+:32] <= 32'h5596d03f;
      fixed_priv_key[394*32+:32] <= 32'hcb6c6202;
      fixed_priv_key[395*32+:32] <= 32'he7fa00df;
      fixed_priv_key[396*32+:32] <= 32'h233df030;
      fixed_priv_key[397*32+:32] <= 32'h9b8333d2;
      fixed_priv_key[398*32+:32] <= 32'h7c944c6f;
      fixed_priv_key[399*32+:32] <= 32'h01cc540b;
      fixed_priv_key[400*32+:32] <= 32'h6bdd2ed0;
      fixed_priv_key[401*32+:32] <= 32'h4ffebb5f;
      fixed_priv_key[402*32+:32] <= 32'hd4eddda4;
      fixed_priv_key[403*32+:32] <= 32'h9cee6f88;
      fixed_priv_key[404*32+:32] <= 32'h39f202ac;
      fixed_priv_key[405*32+:32] <= 32'h7fac8882;
      fixed_priv_key[406*32+:32] <= 32'h40a7e778;
      fixed_priv_key[407*32+:32] <= 32'h305030c5;
      fixed_priv_key[408*32+:32] <= 32'h4a2016fd;
      fixed_priv_key[409*32+:32] <= 32'h616b4693;
      fixed_priv_key[410*32+:32] <= 32'hdfa9c67d;
      fixed_priv_key[411*32+:32] <= 32'hb78d9094;
      fixed_priv_key[412*32+:32] <= 32'h733e7582;
      fixed_priv_key[413*32+:32] <= 32'hfe464941;
      fixed_priv_key[414*32+:32] <= 32'h6ac12d6a;
      fixed_priv_key[415*32+:32] <= 32'h94ffda96;
      fixed_priv_key[416*32+:32] <= 32'had37cb7c;
      fixed_priv_key[417*32+:32] <= 32'hfe077f09;
      fixed_priv_key[418*32+:32] <= 32'hf74f095f;
      fixed_priv_key[419*32+:32] <= 32'h57c65ae3;
      fixed_priv_key[420*32+:32] <= 32'h3796f1f8;
      fixed_priv_key[421*32+:32] <= 32'h15704ffb;
      fixed_priv_key[422*32+:32] <= 32'h2ee2c606;
      fixed_priv_key[423*32+:32] <= 32'h641698e2;
      fixed_priv_key[424*32+:32] <= 32'hee4c4670;
      fixed_priv_key[425*32+:32] <= 32'hc60cbdf5;
      fixed_priv_key[426*32+:32] <= 32'h12677e76;
      fixed_priv_key[427*32+:32] <= 32'h5b8edf4e;
      fixed_priv_key[428*32+:32] <= 32'h6ae35494;
      fixed_priv_key[429*32+:32] <= 32'h7743904a;
      fixed_priv_key[430*32+:32] <= 32'h55f451c9;
      fixed_priv_key[431*32+:32] <= 32'h04e1c657;
      fixed_priv_key[432*32+:32] <= 32'hf60c8544;
      fixed_priv_key[433*32+:32] <= 32'hca62491e;
      fixed_priv_key[434*32+:32] <= 32'h3d702e2f;
      fixed_priv_key[435*32+:32] <= 32'h1230c84b;
      fixed_priv_key[436*32+:32] <= 32'hba1364bf;
      fixed_priv_key[437*32+:32] <= 32'h6a80d996;
      fixed_priv_key[438*32+:32] <= 32'hfe8c2286;
      fixed_priv_key[439*32+:32] <= 32'h749bd1aa;
      fixed_priv_key[440*32+:32] <= 32'h76206cfa;
      fixed_priv_key[441*32+:32] <= 32'h1a433b88;
      fixed_priv_key[442*32+:32] <= 32'h3834d89a;
      fixed_priv_key[443*32+:32] <= 32'h073594c0;
      fixed_priv_key[444*32+:32] <= 32'h19fb894c;
      fixed_priv_key[445*32+:32] <= 32'h55db2ef6;
      fixed_priv_key[446*32+:32] <= 32'h849b7788;
      fixed_priv_key[447*32+:32] <= 32'hcf317ec9;
      fixed_priv_key[448*32+:32] <= 32'h2ddcfafd;
      fixed_priv_key[449*32+:32] <= 32'h8c214f3c;
      fixed_priv_key[450*32+:32] <= 32'h0a958e52;
      fixed_priv_key[451*32+:32] <= 32'ha265ae16;
      fixed_priv_key[452*32+:32] <= 32'h84901daf;
      fixed_priv_key[453*32+:32] <= 32'hce9adc36;
      fixed_priv_key[454*32+:32] <= 32'h8afd2156;
      fixed_priv_key[455*32+:32] <= 32'hf738fc71;
      fixed_priv_key[456*32+:32] <= 32'hf02ba4ac;
      fixed_priv_key[457*32+:32] <= 32'he3a6476a;
      fixed_priv_key[458*32+:32] <= 32'h13e9599e;
      fixed_priv_key[459*32+:32] <= 32'h3d33c0ec;
      fixed_priv_key[460*32+:32] <= 32'h92008cba;
      fixed_priv_key[461*32+:32] <= 32'haeeb14bc;
      fixed_priv_key[462*32+:32] <= 32'ha6f1e4c4;
      fixed_priv_key[463*32+:32] <= 32'h9421db96;
      fixed_priv_key[464*32+:32] <= 32'h4911116c;
      fixed_priv_key[465*32+:32] <= 32'hc7d8ce25;
      fixed_priv_key[466*32+:32] <= 32'hde60ccf0;
      fixed_priv_key[467*32+:32] <= 32'h754c3963;
      fixed_priv_key[468*32+:32] <= 32'h184c2d84;
      fixed_priv_key[469*32+:32] <= 32'hc2302f36;
      fixed_priv_key[470*32+:32] <= 32'h17165a42;
      fixed_priv_key[471*32+:32] <= 32'hd99a6f6b;
      fixed_priv_key[472*32+:32] <= 32'h55e74179;
      fixed_priv_key[473*32+:32] <= 32'h9355bd48;
      fixed_priv_key[474*32+:32] <= 32'hab0eec17;
      fixed_priv_key[475*32+:32] <= 32'h931e602e;
      fixed_priv_key[476*32+:32] <= 32'h12802b17;
      fixed_priv_key[477*32+:32] <= 32'haeacdc19;
      fixed_priv_key[478*32+:32] <= 32'hfd4bbfce;
      fixed_priv_key[479*32+:32] <= 32'h572707b6;
      fixed_priv_key[480*32+:32] <= 32'hffedd3f6;
      fixed_priv_key[481*32+:32] <= 32'h361e5dc4;
      fixed_priv_key[482*32+:32] <= 32'hb5668568;
      fixed_priv_key[483*32+:32] <= 32'hd12a1b76;
      fixed_priv_key[484*32+:32] <= 32'h48207cc2;
      fixed_priv_key[485*32+:32] <= 32'he7ae2dc0;
      fixed_priv_key[486*32+:32] <= 32'h3f1a8815;
      fixed_priv_key[487*32+:32] <= 32'h6ee9a416;
      fixed_priv_key[488*32+:32] <= 32'h62d3ded9;
      fixed_priv_key[489*32+:32] <= 32'h360712f0;
      fixed_priv_key[490*32+:32] <= 32'heb810033;
      fixed_priv_key[491*32+:32] <= 32'h679a44bd;
      fixed_priv_key[492*32+:32] <= 32'hd4dab63e;
      fixed_priv_key[493*32+:32] <= 32'h101da4c5;
      fixed_priv_key[494*32+:32] <= 32'h2d04d965;
      fixed_priv_key[495*32+:32] <= 32'h16da0172;
      fixed_priv_key[496*32+:32] <= 32'h591d9d76;
      fixed_priv_key[497*32+:32] <= 32'h6e7ef73f;
      fixed_priv_key[498*32+:32] <= 32'h0b037146;
      fixed_priv_key[499*32+:32] <= 32'h449bff92;
      fixed_priv_key[500*32+:32] <= 32'h98467568;
      fixed_priv_key[501*32+:32] <= 32'hd55f598e;
      fixed_priv_key[502*32+:32] <= 32'h712258bf;
      fixed_priv_key[503*32+:32] <= 32'h5888206a;
      fixed_priv_key[504*32+:32] <= 32'hfec85a1a;
      fixed_priv_key[505*32+:32] <= 32'h449483fe;
      fixed_priv_key[506*32+:32] <= 32'h253214af;
      fixed_priv_key[507*32+:32] <= 32'hf62553b5;
      fixed_priv_key[508*32+:32] <= 32'he7fc275f;
      fixed_priv_key[509*32+:32] <= 32'hcfe3f0ce;
      fixed_priv_key[510*32+:32] <= 32'h2c5c5963;
      fixed_priv_key[511*32+:32] <= 32'hea979242;
      fixed_priv_key[512*32+:32] <= 32'h779a7672;
      fixed_priv_key[513*32+:32] <= 32'h631495f0;
      fixed_priv_key[514*32+:32] <= 32'hd4d803b2;
      fixed_priv_key[515*32+:32] <= 32'hc7bd89c5;
      fixed_priv_key[516*32+:32] <= 32'h2428cd51;
      fixed_priv_key[517*32+:32] <= 32'hd29058d8;
      fixed_priv_key[518*32+:32] <= 32'h224987aa;
      fixed_priv_key[519*32+:32] <= 32'heb4bbac5;
      fixed_priv_key[520*32+:32] <= 32'h365449c7;
      fixed_priv_key[521*32+:32] <= 32'hd89ada03;
      fixed_priv_key[522*32+:32] <= 32'h566a6d87;
      fixed_priv_key[523*32+:32] <= 32'h5d067d46;
      fixed_priv_key[524*32+:32] <= 32'h89154578;
      fixed_priv_key[525*32+:32] <= 32'h2d6f305b;
      fixed_priv_key[526*32+:32] <= 32'ha53746d7;
      fixed_priv_key[527*32+:32] <= 32'h094c4a22;
      fixed_priv_key[528*32+:32] <= 32'h2b53c672;
      fixed_priv_key[529*32+:32] <= 32'hefccf3e1;
      fixed_priv_key[530*32+:32] <= 32'h1024cc59;
      fixed_priv_key[531*32+:32] <= 32'h644cbe49;
      fixed_priv_key[532*32+:32] <= 32'h8777d52c;
      fixed_priv_key[533*32+:32] <= 32'he050843e;
      fixed_priv_key[534*32+:32] <= 32'h773b887a;
      fixed_priv_key[535*32+:32] <= 32'h54756684;
      fixed_priv_key[536*32+:32] <= 32'h20574a00;
      fixed_priv_key[537*32+:32] <= 32'h198e3097;
      fixed_priv_key[538*32+:32] <= 32'hc9944ef2;
      fixed_priv_key[539*32+:32] <= 32'h5282e71c;
      fixed_priv_key[540*32+:32] <= 32'hb1f9ace1;
      fixed_priv_key[541*32+:32] <= 32'h36d0d576;
      fixed_priv_key[542*32+:32] <= 32'h7c4ce684;
      fixed_priv_key[543*32+:32] <= 32'he28a9729;
      fixed_priv_key[544*32+:32] <= 32'h65e49fa3;
      fixed_priv_key[545*32+:32] <= 32'h8f44da66;
      fixed_priv_key[546*32+:32] <= 32'h877eff88;
      fixed_priv_key[547*32+:32] <= 32'h03a8f7f0;
      fixed_priv_key[548*32+:32] <= 32'h4c478998;
      fixed_priv_key[549*32+:32] <= 32'hce78e370;
      fixed_priv_key[550*32+:32] <= 32'h835d27d6;
      fixed_priv_key[551*32+:32] <= 32'h5f6a7ba2;
      fixed_priv_key[552*32+:32] <= 32'hbf4f7e90;
      fixed_priv_key[553*32+:32] <= 32'h78e183d8;
      fixed_priv_key[554*32+:32] <= 32'h8be6b001;
      fixed_priv_key[555*32+:32] <= 32'h8d95d14d;
      fixed_priv_key[556*32+:32] <= 32'h3ade1fb1;
      fixed_priv_key[557*32+:32] <= 32'h44de0985;
      fixed_priv_key[558*32+:32] <= 32'h709dbf24;
      fixed_priv_key[559*32+:32] <= 32'h43e5f766;
      fixed_priv_key[560*32+:32] <= 32'h50044353;
      fixed_priv_key[561*32+:32] <= 32'haa98ed42;
      fixed_priv_key[562*32+:32] <= 32'h2e956868;
      fixed_priv_key[563*32+:32] <= 32'hf4fb171c;
      fixed_priv_key[564*32+:32] <= 32'hf61a5db6;
      fixed_priv_key[565*32+:32] <= 32'hf31c58fc;
      fixed_priv_key[566*32+:32] <= 32'h9b793f03;
      fixed_priv_key[567*32+:32] <= 32'h1f9f4552;
      fixed_priv_key[568*32+:32] <= 32'h6c302470;
      fixed_priv_key[569*32+:32] <= 32'h5f69fb7d;
      fixed_priv_key[570*32+:32] <= 32'h4b4cd2c5;
      fixed_priv_key[571*32+:32] <= 32'he5d6e920;
      fixed_priv_key[572*32+:32] <= 32'hdac8b24c;
      fixed_priv_key[573*32+:32] <= 32'h1bebba36;
      fixed_priv_key[574*32+:32] <= 32'h0d604fab;
      fixed_priv_key[575*32+:32] <= 32'hd4524e85;
      fixed_priv_key[576*32+:32] <= 32'hff157115;
      fixed_priv_key[577*32+:32] <= 32'h77b9f6b3;
      fixed_priv_key[578*32+:32] <= 32'h4cf36bc3;
      fixed_priv_key[579*32+:32] <= 32'h9e4fb518;
      fixed_priv_key[580*32+:32] <= 32'hb6f03a59;
      fixed_priv_key[581*32+:32] <= 32'h46bc8741;
      fixed_priv_key[582*32+:32] <= 32'h659e217d;
      fixed_priv_key[583*32+:32] <= 32'h2f2a2bb4;
      fixed_priv_key[584*32+:32] <= 32'h07968db9;
      fixed_priv_key[585*32+:32] <= 32'hdd374b7c;
      fixed_priv_key[586*32+:32] <= 32'h6f87e9f3;
      fixed_priv_key[587*32+:32] <= 32'h1612d5ad;
      fixed_priv_key[588*32+:32] <= 32'h2a4b53fb;
      fixed_priv_key[589*32+:32] <= 32'h52281d78;
      fixed_priv_key[590*32+:32] <= 32'he824ec5d;
      fixed_priv_key[591*32+:32] <= 32'hf4c38f29;
      fixed_priv_key[592*32+:32] <= 32'ha2158ce5;
      fixed_priv_key[593*32+:32] <= 32'hd61a9411;
      fixed_priv_key[594*32+:32] <= 32'hc0054569;
      fixed_priv_key[595*32+:32] <= 32'hebfe95d7;
      fixed_priv_key[596*32+:32] <= 32'hfc28d5a3;
      fixed_priv_key[597*32+:32] <= 32'hdb8bf02c;
      fixed_priv_key[598*32+:32] <= 32'hf75bd270;
      fixed_priv_key[599*32+:32] <= 32'hf27a89c9;
      fixed_priv_key[600*32+:32] <= 32'hedea228a;
      fixed_priv_key[601*32+:32] <= 32'he1f752e3;
      fixed_priv_key[602*32+:32] <= 32'h6eb545f0;
      fixed_priv_key[603*32+:32] <= 32'hdf7af6b0;
      fixed_priv_key[604*32+:32] <= 32'hf77a747e;
      fixed_priv_key[605*32+:32] <= 32'hcdc66858;
      fixed_priv_key[606*32+:32] <= 32'h311749d7;
      fixed_priv_key[607*32+:32] <= 32'hda59579f;
      fixed_priv_key[608*32+:32] <= 32'hfa71766c;
      fixed_priv_key[609*32+:32] <= 32'ha76780b5;
      fixed_priv_key[610*32+:32] <= 32'h9653274a;
      fixed_priv_key[611*32+:32] <= 32'h990fc38f;
      fixed_priv_key[612*32+:32] <= 32'h45bb8465;
      fixed_priv_key[613*32+:32] <= 32'ha32306ed;
      fixed_priv_key[614*32+:32] <= 32'heff06673;
      fixed_priv_key[615*32+:32] <= 32'hd011d29f;
      fixed_priv_key[616*32+:32] <= 32'h637ecee7;
      fixed_priv_key[617*32+:32] <= 32'hb550da8c;
      fixed_priv_key[618*32+:32] <= 32'ha75fe076;
      fixed_priv_key[619*32+:32] <= 32'h0caee62e;
      fixed_priv_key[620*32+:32] <= 32'h12c37bbd;
      fixed_priv_key[621*32+:32] <= 32'hd4f89dc1;
      fixed_priv_key[622*32+:32] <= 32'hef34e79b;
      fixed_priv_key[623*32+:32] <= 32'h491655a7;
      fixed_priv_key[624*32+:32] <= 32'h857bd1d2;
      fixed_priv_key[625*32+:32] <= 32'h805873d3;
      fixed_priv_key[626*32+:32] <= 32'h80ae7951;
      fixed_priv_key[627*32+:32] <= 32'h0cadfc8a;
      fixed_priv_key[628*32+:32] <= 32'h8a392995;
      fixed_priv_key[629*32+:32] <= 32'h85138455;
      fixed_priv_key[630*32+:32] <= 32'he2f95f77;
      fixed_priv_key[631*32+:32] <= 32'h0522a4c2;
      fixed_priv_key[632*32+:32] <= 32'haee880c7;
      fixed_priv_key[633*32+:32] <= 32'hc2fa8433;
      fixed_priv_key[634*32+:32] <= 32'hdef388a4;
      fixed_priv_key[635*32+:32] <= 32'h9f030e38;
      fixed_priv_key[636*32+:32] <= 32'h67e7add4;
      fixed_priv_key[637*32+:32] <= 32'hf810515f;
      fixed_priv_key[638*32+:32] <= 32'hc153b0fe;
      fixed_priv_key[639*32+:32] <= 32'hb697111f;
      fixed_priv_key[640*32+:32] <= 32'h00620c89;
      fixed_priv_key[641*32+:32] <= 32'h21031f20;
      fixed_priv_key[642*32+:32] <= 32'h2dd25e4f;
      fixed_priv_key[643*32+:32] <= 32'h354a9e15;
      fixed_priv_key[644*32+:32] <= 32'ha355d8bc;
      fixed_priv_key[645*32+:32] <= 32'h767e0e91;
      fixed_priv_key[646*32+:32] <= 32'h7d34d6f3;
      fixed_priv_key[647*32+:32] <= 32'hd8747fe7;
      fixed_priv_key[648*32+:32] <= 32'h9572f834;
      fixed_priv_key[649*32+:32] <= 32'hfe9215aa;
      fixed_priv_key[650*32+:32] <= 32'h2a00814c;
      fixed_priv_key[651*32+:32] <= 32'heb7d584b;
      fixed_priv_key[652*32+:32] <= 32'h78bebf6e;
      fixed_priv_key[653*32+:32] <= 32'ha85cde2f;
      fixed_priv_key[654*32+:32] <= 32'h73c96806;
      fixed_priv_key[655*32+:32] <= 32'h371a3dfc;
      fixed_priv_key[656*32+:32] <= 32'hf1d7e399;
      fixed_priv_key[657*32+:32] <= 32'h5fbe77c3;
      fixed_priv_key[658*32+:32] <= 32'ha32eb77a;
      fixed_priv_key[659*32+:32] <= 32'hc6feddc0;
      fixed_priv_key[660*32+:32] <= 32'hc00b2e3d;
      fixed_priv_key[661*32+:32] <= 32'h9d05f7fa;
      fixed_priv_key[662*32+:32] <= 32'hb4f52184;
      fixed_priv_key[663*32+:32] <= 32'h91a1f29b;
      fixed_priv_key[664*32+:32] <= 32'hac465ee9;
      fixed_priv_key[665*32+:32] <= 32'h94e6e8cb;
      fixed_priv_key[666*32+:32] <= 32'h6b7888b7;
      fixed_priv_key[667*32+:32] <= 32'hd046c7bd;
      fixed_priv_key[668*32+:32] <= 32'h0f548932;
      fixed_priv_key[669*32+:32] <= 32'h7c2eca99;
      fixed_priv_key[670*32+:32] <= 32'h4e3cfd8e;
      fixed_priv_key[671*32+:32] <= 32'h4cce717b;
      fixed_priv_key[672*32+:32] <= 32'hab3cdeb1;
      fixed_priv_key[673*32+:32] <= 32'h0089c5f9;
      fixed_priv_key[674*32+:32] <= 32'h0e80e06b;
      fixed_priv_key[675*32+:32] <= 32'hd75ec51f;
      fixed_priv_key[676*32+:32] <= 32'hacc60cd8;
      fixed_priv_key[677*32+:32] <= 32'hf1fd2a0b;
      fixed_priv_key[678*32+:32] <= 32'hc42fcbb6;
      fixed_priv_key[679*32+:32] <= 32'h19162077;
      fixed_priv_key[680*32+:32] <= 32'h17aeda48;
      fixed_priv_key[681*32+:32] <= 32'h2003b845;
      fixed_priv_key[682*32+:32] <= 32'hd0b896d2;
      fixed_priv_key[683*32+:32] <= 32'hd41ee694;
      fixed_priv_key[684*32+:32] <= 32'h7f065734;
      fixed_priv_key[685*32+:32] <= 32'he13ff55a;
      fixed_priv_key[686*32+:32] <= 32'h9d33ae6a;
      fixed_priv_key[687*32+:32] <= 32'h4e250684;
      fixed_priv_key[688*32+:32] <= 32'h5e8564ee;
      fixed_priv_key[689*32+:32] <= 32'h8c889e9f;
      fixed_priv_key[690*32+:32] <= 32'h820bb77b;
      fixed_priv_key[691*32+:32] <= 32'ha5615a67;
      fixed_priv_key[692*32+:32] <= 32'h0ad0c305;
      fixed_priv_key[693*32+:32] <= 32'ha782faaa;
      fixed_priv_key[694*32+:32] <= 32'h8453d6ca;
      fixed_priv_key[695*32+:32] <= 32'h4304cf56;
      fixed_priv_key[696*32+:32] <= 32'h599e9895;
      fixed_priv_key[697*32+:32] <= 32'hb3db017f;
      fixed_priv_key[698*32+:32] <= 32'h80ac9064;
      fixed_priv_key[699*32+:32] <= 32'h8a34e297;
      fixed_priv_key[700*32+:32] <= 32'h6c3755fa;
      fixed_priv_key[701*32+:32] <= 32'hb71fbabf;
      fixed_priv_key[702*32+:32] <= 32'he87b412e;
      fixed_priv_key[703*32+:32] <= 32'h01dcc34e;
      fixed_priv_key[704*32+:32] <= 32'h7f167157;
      fixed_priv_key[705*32+:32] <= 32'hd54d0776;
      fixed_priv_key[706*32+:32] <= 32'h30de33e5;
      fixed_priv_key[707*32+:32] <= 32'hb98036e3;
      fixed_priv_key[708*32+:32] <= 32'h3fdd42fa;
      fixed_priv_key[709*32+:32] <= 32'he1bf5961;
      fixed_priv_key[710*32+:32] <= 32'h9eb52316;
      fixed_priv_key[711*32+:32] <= 32'h27a828a5;
      fixed_priv_key[712*32+:32] <= 32'hee2b8d2e;
      fixed_priv_key[713*32+:32] <= 32'hcc8880f4;
      fixed_priv_key[714*32+:32] <= 32'h1222e57a;
      fixed_priv_key[715*32+:32] <= 32'h09cde52b;
      fixed_priv_key[716*32+:32] <= 32'hcac344e3;
      fixed_priv_key[717*32+:32] <= 32'h9d180527;
      fixed_priv_key[718*32+:32] <= 32'he537bb82;
      fixed_priv_key[719*32+:32] <= 32'ha3342cc8;
      fixed_priv_key[720*32+:32] <= 32'h3b9c3e52;
      fixed_priv_key[721*32+:32] <= 32'hdfab3cbe;
      fixed_priv_key[722*32+:32] <= 32'h289c0ca9;
      fixed_priv_key[723*32+:32] <= 32'hfcbfe4e9;
      fixed_priv_key[724*32+:32] <= 32'hc8ae7057;
      fixed_priv_key[725*32+:32] <= 32'hdcaeda64;
      fixed_priv_key[726*32+:32] <= 32'h2a96066d;
      fixed_priv_key[727*32+:32] <= 32'h800accd4;
      fixed_priv_key[728*32+:32] <= 32'h8aa2ea84;
      fixed_priv_key[729*32+:32] <= 32'h7d2bd3ef;
      fixed_priv_key[730*32+:32] <= 32'h9e03488b;
      fixed_priv_key[731*32+:32] <= 32'h30d532b6;
      fixed_priv_key[732*32+:32] <= 32'h1953438e;
      fixed_priv_key[733*32+:32] <= 32'h2169dc80;
      fixed_priv_key[734*32+:32] <= 32'h11000db9;
      fixed_priv_key[735*32+:32] <= 32'hf15fa6ef;
      fixed_priv_key[736*32+:32] <= 32'h81f30d73;
      fixed_priv_key[737*32+:32] <= 32'hd9a14484;
      fixed_priv_key[738*32+:32] <= 32'h5c80e31e;
      fixed_priv_key[739*32+:32] <= 32'h20f489be;
      fixed_priv_key[740*32+:32] <= 32'h2a6809f1;
      fixed_priv_key[741*32+:32] <= 32'h3d05e961;
      fixed_priv_key[742*32+:32] <= 32'h0ac37b87;
      fixed_priv_key[743*32+:32] <= 32'h7cb30f18;
      fixed_priv_key[744*32+:32] <= 32'hdb11071f;
      fixed_priv_key[745*32+:32] <= 32'h61485e02;
      fixed_priv_key[746*32+:32] <= 32'hfa185daa;
      fixed_priv_key[747*32+:32] <= 32'ha18f4c54;
      fixed_priv_key[748*32+:32] <= 32'hd0c2dfd4;
      fixed_priv_key[749*32+:32] <= 32'h3b7281e5;
      fixed_priv_key[750*32+:32] <= 32'h89b5b368;
      fixed_priv_key[751*32+:32] <= 32'hc0aefb89;
      fixed_priv_key[752*32+:32] <= 32'hbf5b84b1;
      fixed_priv_key[753*32+:32] <= 32'h3d100442;
      fixed_priv_key[754*32+:32] <= 32'ha124e80f;
      fixed_priv_key[755*32+:32] <= 32'h12c06b5d;
      fixed_priv_key[756*32+:32] <= 32'hc2e47350;
      fixed_priv_key[757*32+:32] <= 32'ha67bbb6c;
      fixed_priv_key[758*32+:32] <= 32'h01f89c69;
      fixed_priv_key[759*32+:32] <= 32'h0a56a4b6;
      fixed_priv_key[760*32+:32] <= 32'h02542a46;
      fixed_priv_key[761*32+:32] <= 32'h9e4e74d9;
      fixed_priv_key[762*32+:32] <= 32'h76d9d745;
      fixed_priv_key[763*32+:32] <= 32'h2a11beb0;
      fixed_priv_key[764*32+:32] <= 32'h37d068dd;
      fixed_priv_key[765*32+:32] <= 32'h3ddde304;
      fixed_priv_key[766*32+:32] <= 32'h4c5283b0;
      fixed_priv_key[767*32+:32] <= 32'h0e7e9430;
      fixed_priv_key[768*32+:32] <= 32'h68f7467e;
      fixed_priv_key[769*32+:32] <= 32'h1cfef021;
      fixed_priv_key[770*32+:32] <= 32'hc58a9f08;
      fixed_priv_key[771*32+:32] <= 32'h825fc85e;
      fixed_priv_key[772*32+:32] <= 32'h4d0f3a5f;
      fixed_priv_key[773*32+:32] <= 32'h7b21e3e1;
      fixed_priv_key[774*32+:32] <= 32'hf0576566;
      fixed_priv_key[775*32+:32] <= 32'h6b679c00;
      fixed_priv_key[776*32+:32] <= 32'h4f4ce3f8;
      fixed_priv_key[777*32+:32] <= 32'h091da3ec;
      fixed_priv_key[778*32+:32] <= 32'he9cf80ad;
      fixed_priv_key[779*32+:32] <= 32'hbf86cab1;
      fixed_priv_key[780*32+:32] <= 32'h457c8a7a;
      fixed_priv_key[781*32+:32] <= 32'h8203a679;
      fixed_priv_key[782*32+:32] <= 32'h5f919199;
      fixed_priv_key[783*32+:32] <= 32'h7215444c;
      fixed_priv_key[784*32+:32] <= 32'h654b184a;
      fixed_priv_key[785*32+:32] <= 32'h47a424f3;
      fixed_priv_key[786*32+:32] <= 32'hcd1e92cb;
      fixed_priv_key[787*32+:32] <= 32'h0ad1c55c;
      fixed_priv_key[788*32+:32] <= 32'ha0ff4134;
      fixed_priv_key[789*32+:32] <= 32'hc8fe1db6;
      fixed_priv_key[790*32+:32] <= 32'hde23029f;
      fixed_priv_key[791*32+:32] <= 32'h4de5505a;
      fixed_priv_key[792*32+:32] <= 32'hef763de4;
      fixed_priv_key[793*32+:32] <= 32'h57933fb6;
      fixed_priv_key[794*32+:32] <= 32'hff6eb5a0;
      fixed_priv_key[795*32+:32] <= 32'hd1db42cd;
      fixed_priv_key[796*32+:32] <= 32'hacc1ef26;
      fixed_priv_key[797*32+:32] <= 32'h5c5486d0;
      fixed_priv_key[798*32+:32] <= 32'h366e1cfb;
      fixed_priv_key[799*32+:32] <= 32'h24090f84;
      fixed_priv_key[800*32+:32] <= 32'hb26510db;
      fixed_priv_key[801*32+:32] <= 32'h4b9b5527;
      fixed_priv_key[802*32+:32] <= 32'hd4f99af5;
      fixed_priv_key[803*32+:32] <= 32'h7441a06e;
      fixed_priv_key[804*32+:32] <= 32'h302adafb;
      fixed_priv_key[805*32+:32] <= 32'hd01fb146;
      fixed_priv_key[806*32+:32] <= 32'hb922543d;
      fixed_priv_key[807*32+:32] <= 32'h0568a250;
      fixed_priv_key[808*32+:32] <= 32'hdfcc3c2e;
      fixed_priv_key[809*32+:32] <= 32'h20170cd8;
      fixed_priv_key[810*32+:32] <= 32'h90f04286;
      fixed_priv_key[811*32+:32] <= 32'hd4fa5cc5;
      fixed_priv_key[812*32+:32] <= 32'h37ec92a7;
      fixed_priv_key[813*32+:32] <= 32'h54916715;
      fixed_priv_key[814*32+:32] <= 32'hb341b031;
      fixed_priv_key[815*32+:32] <= 32'hb3e3a041;
      fixed_priv_key[816*32+:32] <= 32'hb121d005;
      fixed_priv_key[817*32+:32] <= 32'h89f6d669;
      fixed_priv_key[818*32+:32] <= 32'h6dc0fbc4;
      fixed_priv_key[819*32+:32] <= 32'h081e43eb;
      fixed_priv_key[820*32+:32] <= 32'h43c68287;
      fixed_priv_key[821*32+:32] <= 32'hae1e0b3f;
      fixed_priv_key[822*32+:32] <= 32'h05aca38b;
      fixed_priv_key[823*32+:32] <= 32'hdf769f22;
      fixed_priv_key[824*32+:32] <= 32'hcc832b81;
      fixed_priv_key[825*32+:32] <= 32'h36fb0b85;
      fixed_priv_key[826*32+:32] <= 32'h98b1b58d;
      fixed_priv_key[827*32+:32] <= 32'h6f71c4f1;
      fixed_priv_key[828*32+:32] <= 32'h0cc6711c;
      fixed_priv_key[829*32+:32] <= 32'h1b3964fb;
      fixed_priv_key[830*32+:32] <= 32'h21b01f2c;
      fixed_priv_key[831*32+:32] <= 32'hf49df9c6;
      fixed_priv_key[832*32+:32] <= 32'hcba770a7;
      fixed_priv_key[833*32+:32] <= 32'h806fe081;
      fixed_priv_key[834*32+:32] <= 32'h4998de85;
      fixed_priv_key[835*32+:32] <= 32'h4dedb65b;
      fixed_priv_key[836*32+:32] <= 32'hda77ce3d;
      fixed_priv_key[837*32+:32] <= 32'h42c3e03f;
      fixed_priv_key[838*32+:32] <= 32'hbec20e1d;
      fixed_priv_key[839*32+:32] <= 32'h1bdc4e08;
      fixed_priv_key[840*32+:32] <= 32'hce147918;
      fixed_priv_key[841*32+:32] <= 32'h81fecd62;
      fixed_priv_key[842*32+:32] <= 32'hfa5feb57;
      fixed_priv_key[843*32+:32] <= 32'h2fb5bf01;
      fixed_priv_key[844*32+:32] <= 32'h3ea830ad;
      fixed_priv_key[845*32+:32] <= 32'h2c3ec1d1;
      fixed_priv_key[846*32+:32] <= 32'he7ffc684;
      fixed_priv_key[847*32+:32] <= 32'h5c5e2a22;
      fixed_priv_key[848*32+:32] <= 32'h4956176e;
      fixed_priv_key[849*32+:32] <= 32'h84d4d19f;
      fixed_priv_key[850*32+:32] <= 32'hfdd977c7;
      fixed_priv_key[851*32+:32] <= 32'h98efefaa;
      fixed_priv_key[852*32+:32] <= 32'h11c18335;
      fixed_priv_key[853*32+:32] <= 32'h7fcee7b0;
      fixed_priv_key[854*32+:32] <= 32'h66617022;
      fixed_priv_key[855*32+:32] <= 32'h5720ff16;
      fixed_priv_key[856*32+:32] <= 32'hdc960079;
      fixed_priv_key[857*32+:32] <= 32'hb9bc77f3;
      fixed_priv_key[858*32+:32] <= 32'hea1e8dea;
      fixed_priv_key[859*32+:32] <= 32'h9b8dae51;
      fixed_priv_key[860*32+:32] <= 32'h8a0b0d73;
      fixed_priv_key[861*32+:32] <= 32'h08d743c3;
      fixed_priv_key[862*32+:32] <= 32'he6aa5d40;
      fixed_priv_key[863*32+:32] <= 32'he327c92f;
      fixed_priv_key[864*32+:32] <= 32'hf697e2bd;
      fixed_priv_key[865*32+:32] <= 32'hf5a589b7;
      fixed_priv_key[866*32+:32] <= 32'hf5f9dae2;
      fixed_priv_key[867*32+:32] <= 32'hf53f6411;
      fixed_priv_key[868*32+:32] <= 32'h8f0f0357;
      fixed_priv_key[869*32+:32] <= 32'h7ac3d2fd;
      fixed_priv_key[870*32+:32] <= 32'h30db4038;
      fixed_priv_key[871*32+:32] <= 32'h81a605fc;
      fixed_priv_key[872*32+:32] <= 32'hb5e7dc7e;
      fixed_priv_key[873*32+:32] <= 32'h00e918fb;
      fixed_priv_key[874*32+:32] <= 32'h2a4ee98b;
      fixed_priv_key[875*32+:32] <= 32'h02da33ba;
      fixed_priv_key[876*32+:32] <= 32'h11f95ccd;
      fixed_priv_key[877*32+:32] <= 32'hb74454f7;
      fixed_priv_key[878*32+:32] <= 32'h42f75dc3;
      fixed_priv_key[879*32+:32] <= 32'hfa3047da;
      fixed_priv_key[880*32+:32] <= 32'h63bd4f2b;
      fixed_priv_key[881*32+:32] <= 32'h7e8c9175;
      fixed_priv_key[882*32+:32] <= 32'hcd5a5802;
      fixed_priv_key[883*32+:32] <= 32'h0d4a57af;
      fixed_priv_key[884*32+:32] <= 32'h360637e2;
      fixed_priv_key[885*32+:32] <= 32'h8d7e856e;
      fixed_priv_key[886*32+:32] <= 32'hd43bdc0c;
      fixed_priv_key[887*32+:32] <= 32'h98ff639b;
      fixed_priv_key[888*32+:32] <= 32'hedeb6cc3;
      fixed_priv_key[889*32+:32] <= 32'h44b36291;
      fixed_priv_key[890*32+:32] <= 32'h2936c58d;
      fixed_priv_key[891*32+:32] <= 32'h29556e23;
      fixed_priv_key[892*32+:32] <= 32'hc6454a3d;
      fixed_priv_key[893*32+:32] <= 32'hd27652fa;
      fixed_priv_key[894*32+:32] <= 32'h0db5a008;
      fixed_priv_key[895*32+:32] <= 32'hbf5416d9;
      fixed_priv_key[896*32+:32] <= 32'haf7383aa;
      fixed_priv_key[897*32+:32] <= 32'h62c14d13;
      fixed_priv_key[898*32+:32] <= 32'h0859f016;
      fixed_priv_key[899*32+:32] <= 32'hfd1dceb0;
      fixed_priv_key[900*32+:32] <= 32'h59a60f72;
      fixed_priv_key[901*32+:32] <= 32'hb1d421fa;
      fixed_priv_key[902*32+:32] <= 32'h1e5a37b1;
      fixed_priv_key[903*32+:32] <= 32'hafb3aa29;
      fixed_priv_key[904*32+:32] <= 32'hba731cd0;
      fixed_priv_key[905*32+:32] <= 32'h9bf38e65;
      fixed_priv_key[906*32+:32] <= 32'h37494f19;
      fixed_priv_key[907*32+:32] <= 32'h70461f29;
      fixed_priv_key[908*32+:32] <= 32'hc2f3ec41;
      fixed_priv_key[909*32+:32] <= 32'h1cf056c2;
      fixed_priv_key[910*32+:32] <= 32'h7cae5c13;
      fixed_priv_key[911*32+:32] <= 32'h5aa8b2e9;
      fixed_priv_key[912*32+:32] <= 32'he7d9264f;
      fixed_priv_key[913*32+:32] <= 32'hdaef537a;
      fixed_priv_key[914*32+:32] <= 32'hd4b4ef1c;
      fixed_priv_key[915*32+:32] <= 32'hb2adaf4c;
      fixed_priv_key[916*32+:32] <= 32'h70e0aff0;
      fixed_priv_key[917*32+:32] <= 32'h3475dbfb;
      fixed_priv_key[918*32+:32] <= 32'hf0fa99e5;
      fixed_priv_key[919*32+:32] <= 32'h1ca7c411;
      fixed_priv_key[920*32+:32] <= 32'h86557d8e;
      fixed_priv_key[921*32+:32] <= 32'h17bf9324;
      fixed_priv_key[922*32+:32] <= 32'hab29b233;
      fixed_priv_key[923*32+:32] <= 32'hbefc6e77;
      fixed_priv_key[924*32+:32] <= 32'h8c4511af;
      fixed_priv_key[925*32+:32] <= 32'hee009420;
      fixed_priv_key[926*32+:32] <= 32'hce42c36f;
      fixed_priv_key[927*32+:32] <= 32'h50e7bbce;
      fixed_priv_key[928*32+:32] <= 32'h4a89aeca;
      fixed_priv_key[929*32+:32] <= 32'hd3e2bcad;
      fixed_priv_key[930*32+:32] <= 32'ha63fda48;
      fixed_priv_key[931*32+:32] <= 32'h36d1b078;
      fixed_priv_key[932*32+:32] <= 32'had0e8817;
      fixed_priv_key[933*32+:32] <= 32'h017f739a;
      fixed_priv_key[934*32+:32] <= 32'h661236d6;
      fixed_priv_key[935*32+:32] <= 32'hc72f6b05;
      fixed_priv_key[936*32+:32] <= 32'hb7234b0e;
      fixed_priv_key[937*32+:32] <= 32'h75c29f70;
      fixed_priv_key[938*32+:32] <= 32'hb390ecb6;
      fixed_priv_key[939*32+:32] <= 32'h667c9c35;
      fixed_priv_key[940*32+:32] <= 32'h7a266bef;
      fixed_priv_key[941*32+:32] <= 32'h16401fb4;
      fixed_priv_key[942*32+:32] <= 32'h3cb4cb90;
      fixed_priv_key[943*32+:32] <= 32'h0b6efaea;
      fixed_priv_key[944*32+:32] <= 32'hea405fee;
      fixed_priv_key[945*32+:32] <= 32'hcff632f8;
      fixed_priv_key[946*32+:32] <= 32'h220cf872;
      fixed_priv_key[947*32+:32] <= 32'h22983079;
      fixed_priv_key[948*32+:32] <= 32'h17f64707;
      fixed_priv_key[949*32+:32] <= 32'h6e16e44d;
      fixed_priv_key[950*32+:32] <= 32'h647a1b40;
      fixed_priv_key[951*32+:32] <= 32'hf0e61176;
      fixed_priv_key[952*32+:32] <= 32'ha85e81e5;
      fixed_priv_key[953*32+:32] <= 32'h981c4882;
      fixed_priv_key[954*32+:32] <= 32'h39d0e3ab;
      fixed_priv_key[955*32+:32] <= 32'hb81950fb;
      fixed_priv_key[956*32+:32] <= 32'h758e0469;
      fixed_priv_key[957*32+:32] <= 32'h9af00f70;
      fixed_priv_key[958*32+:32] <= 32'h55125d9d;
      fixed_priv_key[959*32+:32] <= 32'h73d55f09;
      fixed_priv_key[960*32+:32] <= 32'h4a52e8b6;
      fixed_priv_key[961*32+:32] <= 32'h12248c30;
      fixed_priv_key[962*32+:32] <= 32'h7cb04dce;
      fixed_priv_key[963*32+:32] <= 32'h0c8122d4;
      fixed_priv_key[964*32+:32] <= 32'h2d738871;
      fixed_priv_key[965*32+:32] <= 32'h84d94d41;
      fixed_priv_key[966*32+:32] <= 32'ha7d1bf97;
      fixed_priv_key[967*32+:32] <= 32'hdd6db774;
      fixed_priv_key[968*32+:32] <= 32'h1e90e2fc;
      fixed_priv_key[969*32+:32] <= 32'h68753129;
      fixed_priv_key[970*32+:32] <= 32'h33589118;
      fixed_priv_key[971*32+:32] <= 32'hd6168939;
      fixed_priv_key[972*32+:32] <= 32'haee623c3;
      fixed_priv_key[973*32+:32] <= 32'h6c4aecce;
      fixed_priv_key[974*32+:32] <= 32'ha4998e8e;
      fixed_priv_key[975*32+:32] <= 32'h1e2e42dc;
      fixed_priv_key[976*32+:32] <= 32'hc0097c7e;
      fixed_priv_key[977*32+:32] <= 32'h00ad30a2;
      fixed_priv_key[978*32+:32] <= 32'he5fd9056;
      fixed_priv_key[979*32+:32] <= 32'hd5c61b0a;
      fixed_priv_key[980*32+:32] <= 32'hfa92586a;
      fixed_priv_key[981*32+:32] <= 32'h8565ff15;
      fixed_priv_key[982*32+:32] <= 32'ha55450ec;
      fixed_priv_key[983*32+:32] <= 32'hc9ff3ce3;
      fixed_priv_key[984*32+:32] <= 32'hacc774b5;
      fixed_priv_key[985*32+:32] <= 32'hfbab0da4;
      fixed_priv_key[986*32+:32] <= 32'he27c0cb5;
      fixed_priv_key[987*32+:32] <= 32'h8bcdc380;
      fixed_priv_key[988*32+:32] <= 32'h92a90b00;
      fixed_priv_key[989*32+:32] <= 32'h5be027dc;
      fixed_priv_key[990*32+:32] <= 32'h2d03fd0b;
      fixed_priv_key[991*32+:32] <= 32'h42418ea1;
      fixed_priv_key[992*32+:32] <= 32'h0bb2cae7;
      fixed_priv_key[993*32+:32] <= 32'h57c8a09c;
      fixed_priv_key[994*32+:32] <= 32'hd4a6baf2;
      fixed_priv_key[995*32+:32] <= 32'hf8cb93c4;
      fixed_priv_key[996*32+:32] <= 32'hb9ea15ce;
      fixed_priv_key[997*32+:32] <= 32'h93cd260d;
      fixed_priv_key[998*32+:32] <= 32'h5a51e08c;
      fixed_priv_key[999*32+:32] <= 32'hb9d03eed;
      fixed_priv_key[1000*32+:32] <= 32'h7153424c;
      fixed_priv_key[1001*32+:32] <= 32'h745d2f76;
      fixed_priv_key[1002*32+:32] <= 32'h3733564c;
      fixed_priv_key[1003*32+:32] <= 32'h9de2ba16;
      fixed_priv_key[1004*32+:32] <= 32'he6e4d180;
      fixed_priv_key[1005*32+:32] <= 32'hb7cde3ad;
      fixed_priv_key[1006*32+:32] <= 32'h898f0dd8;
      fixed_priv_key[1007*32+:32] <= 32'h53c2105c;
      fixed_priv_key[1008*32+:32] <= 32'h76fd20df;
      fixed_priv_key[1009*32+:32] <= 32'h59b619a7;
      fixed_priv_key[1010*32+:32] <= 32'hdfd091a3;
      fixed_priv_key[1011*32+:32] <= 32'h687c0a4a;
      fixed_priv_key[1012*32+:32] <= 32'h6dc860af;
      fixed_priv_key[1013*32+:32] <= 32'he0e319fa;
      fixed_priv_key[1014*32+:32] <= 32'hb4845801;
      fixed_priv_key[1015*32+:32] <= 32'hc0d87cb9;
      fixed_priv_key[1016*32+:32] <= 32'hd703559c;
      fixed_priv_key[1017*32+:32] <= 32'h4a3438e9;
      fixed_priv_key[1018*32+:32] <= 32'h7b8b113d;
      fixed_priv_key[1019*32+:32] <= 32'h33e89b11;
      fixed_priv_key[1020*32+:32] <= 32'hdd664125;
      fixed_priv_key[1021*32+:32] <= 32'h9c0f43e1;
      fixed_priv_key[1022*32+:32] <= 32'hafa5fac9;
      fixed_priv_key[1023*32+:32] <= 32'h4297acfd;
      fixed_priv_key[1024*32+:32] <= 32'hbbf6c563;
      fixed_priv_key[1025*32+:32] <= 32'he9a2adc3;
      fixed_priv_key[1026*32+:32] <= 32'h817c6a5a;
      fixed_priv_key[1027*32+:32] <= 32'he28bd2ec;
      fixed_priv_key[1028*32+:32] <= 32'h7ed6e988;
      fixed_priv_key[1029*32+:32] <= 32'h83518ebf;
      fixed_priv_key[1030*32+:32] <= 32'h8d637306;
      fixed_priv_key[1031*32+:32] <= 32'hddfe1913;
      fixed_priv_key[1032*32+:32] <= 32'h0b2f296a;
      fixed_priv_key[1033*32+:32] <= 32'hd5f85977;
      fixed_priv_key[1034*32+:32] <= 32'h7819b1bf;
      fixed_priv_key[1035*32+:32] <= 32'hd97447fe;
      fixed_priv_key[1036*32+:32] <= 32'hefff3fd5;
      fixed_priv_key[1037*32+:32] <= 32'hf0cb3f51;
      fixed_priv_key[1038*32+:32] <= 32'hf220bbdb;
      fixed_priv_key[1039*32+:32] <= 32'hf055a3bf;
      fixed_priv_key[1040*32+:32] <= 32'h497b3a23;
      fixed_priv_key[1041*32+:32] <= 32'h7d529e55;
      fixed_priv_key[1042*32+:32] <= 32'h3e93ffbc;
      fixed_priv_key[1043*32+:32] <= 32'hc9f1f50a;
      fixed_priv_key[1044*32+:32] <= 32'h24e200c9;
      fixed_priv_key[1045*32+:32] <= 32'h2857b89c;
      fixed_priv_key[1046*32+:32] <= 32'he3a80d19;
      fixed_priv_key[1047*32+:32] <= 32'h25c564fb;
      fixed_priv_key[1048*32+:32] <= 32'hcebcb493;
      fixed_priv_key[1049*32+:32] <= 32'hbcaeedf6;
      fixed_priv_key[1050*32+:32] <= 32'hadea656f;
      fixed_priv_key[1051*32+:32] <= 32'hdbc57d69;
      fixed_priv_key[1052*32+:32] <= 32'h75914f4b;
      fixed_priv_key[1053*32+:32] <= 32'hb690edba;
      fixed_priv_key[1054*32+:32] <= 32'h9bc3bc17;
      fixed_priv_key[1055*32+:32] <= 32'he21080e3;
      fixed_priv_key[1056*32+:32] <= 32'hc38c630d;
      fixed_priv_key[1057*32+:32] <= 32'h517817a3;
      fixed_priv_key[1058*32+:32] <= 32'hc483f842;
      fixed_priv_key[1059*32+:32] <= 32'hf07d85ef;
      fixed_priv_key[1060*32+:32] <= 32'hac206ba3;
      fixed_priv_key[1061*32+:32] <= 32'hcf5f06ec;
      fixed_priv_key[1062*32+:32] <= 32'h5520dfdc;
      fixed_priv_key[1063*32+:32] <= 32'ha5229a29;
      fixed_priv_key[1064*32+:32] <= 32'hae064895;
      fixed_priv_key[1065*32+:32] <= 32'h8e63877a;
      fixed_priv_key[1066*32+:32] <= 32'hd983281e;
      fixed_priv_key[1067*32+:32] <= 32'h99abf9ae;
      fixed_priv_key[1068*32+:32] <= 32'h2889e94e;
      fixed_priv_key[1069*32+:32] <= 32'h6c81140a;
      fixed_priv_key[1070*32+:32] <= 32'h21be5038;
      fixed_priv_key[1071*32+:32] <= 32'h3c05f894;
      fixed_priv_key[1072*32+:32] <= 32'h5528f988;
      fixed_priv_key[1073*32+:32] <= 32'h62271f86;
      fixed_priv_key[1074*32+:32] <= 32'h30f9127e;
      fixed_priv_key[1075*32+:32] <= 32'h70353b50;
      fixed_priv_key[1076*32+:32] <= 32'hf24c44e0;
      fixed_priv_key[1077*32+:32] <= 32'h3a914ee2;
      fixed_priv_key[1078*32+:32] <= 32'h0ee39caa;
      fixed_priv_key[1079*32+:32] <= 32'ha4feb309;
      fixed_priv_key[1080*32+:32] <= 32'h5cd261c6;
      fixed_priv_key[1081*32+:32] <= 32'h2b644759;
      fixed_priv_key[1082*32+:32] <= 32'h20af71a3;
      fixed_priv_key[1083*32+:32] <= 32'hd36f312d;
      fixed_priv_key[1084*32+:32] <= 32'hfd6f7605;
      fixed_priv_key[1085*32+:32] <= 32'h07ceb50a;
      fixed_priv_key[1086*32+:32] <= 32'h9ff32c2d;
      fixed_priv_key[1087*32+:32] <= 32'hfd56bc44;
      fixed_priv_key[1088*32+:32] <= 32'he1ca5cdf;
      fixed_priv_key[1089*32+:32] <= 32'h71b855bc;
      fixed_priv_key[1090*32+:32] <= 32'hb541a288;
      fixed_priv_key[1091*32+:32] <= 32'h48fbb34a;
      fixed_priv_key[1092*32+:32] <= 32'h0bc51d24;
      fixed_priv_key[1093*32+:32] <= 32'h81685edc;
      fixed_priv_key[1094*32+:32] <= 32'h9135055f;
      fixed_priv_key[1095*32+:32] <= 32'he79f27ae;
      fixed_priv_key[1096*32+:32] <= 32'hce46ea1d;
      fixed_priv_key[1097*32+:32] <= 32'hcc247967;
      fixed_priv_key[1098*32+:32] <= 32'h29e0da29;
      fixed_priv_key[1099*32+:32] <= 32'h2a55a127;
      fixed_priv_key[1100*32+:32] <= 32'h127371a8;
      fixed_priv_key[1101*32+:32] <= 32'hce4a7dd3;
      fixed_priv_key[1102*32+:32] <= 32'h9c64603a;
      fixed_priv_key[1103*32+:32] <= 32'he6b260b0;
      fixed_priv_key[1104*32+:32] <= 32'h601cc305;
      fixed_priv_key[1105*32+:32] <= 32'h332aff00;
      fixed_priv_key[1106*32+:32] <= 32'hd89db0d4;
      fixed_priv_key[1107*32+:32] <= 32'h92fe9bea;
      fixed_priv_key[1108*32+:32] <= 32'hc0a8c70f;
      fixed_priv_key[1109*32+:32] <= 32'hef6cff80;
      fixed_priv_key[1110*32+:32] <= 32'h27d7c412;
      fixed_priv_key[1111*32+:32] <= 32'h8e1578f9;
      fixed_priv_key[1112*32+:32] <= 32'h430c0616;
      fixed_priv_key[1113*32+:32] <= 32'h9646d565;
      fixed_priv_key[1114*32+:32] <= 32'h74295b09;
      fixed_priv_key[1115*32+:32] <= 32'he070f15c;
      fixed_priv_key[1116*32+:32] <= 32'h9e7ed788;
      fixed_priv_key[1117*32+:32] <= 32'h34e2aef1;
      fixed_priv_key[1118*32+:32] <= 32'h7aad92c7;
      fixed_priv_key[1119*32+:32] <= 32'h2b86ce03;
      fixed_priv_key[1120*32+:32] <= 32'h826847e9;
      fixed_priv_key[1121*32+:32] <= 32'h87e66004;
      fixed_priv_key[1122*32+:32] <= 32'hbfa071c2;
      fixed_priv_key[1123*32+:32] <= 32'h67f75ee0;
      fixed_priv_key[1124*32+:32] <= 32'h97b55ece;
      fixed_priv_key[1125*32+:32] <= 32'h44ea84d4;
      fixed_priv_key[1126*32+:32] <= 32'h9618f2e7;
      fixed_priv_key[1127*32+:32] <= 32'h93e4de71;
      fixed_priv_key[1128*32+:32] <= 32'h8c550169;
      fixed_priv_key[1129*32+:32] <= 32'h48142e7d;
      fixed_priv_key[1130*32+:32] <= 32'hb0fc195d;
      fixed_priv_key[1131*32+:32] <= 32'h73696ae4;
      fixed_priv_key[1132*32+:32] <= 32'h541b7460;
      fixed_priv_key[1133*32+:32] <= 32'h6c02d537;
      fixed_priv_key[1134*32+:32] <= 32'h46f94c86;
      fixed_priv_key[1135*32+:32] <= 32'h036bcff2;
      fixed_priv_key[1136*32+:32] <= 32'h029f0348;
      fixed_priv_key[1137*32+:32] <= 32'h189866b8;
      fixed_priv_key[1138*32+:32] <= 32'h8c9775ed;
      fixed_priv_key[1139*32+:32] <= 32'h59f099ac;
      fixed_priv_key[1140*32+:32] <= 32'hea179b19;
      fixed_priv_key[1141*32+:32] <= 32'ha850e254;
      fixed_priv_key[1142*32+:32] <= 32'h5f0ff89b;
      fixed_priv_key[1143*32+:32] <= 32'h5b520a5d;
      fixed_priv_key[1144*32+:32] <= 32'h5054083b;
      fixed_priv_key[1145*32+:32] <= 32'h8288e32f;
      fixed_priv_key[1146*32+:32] <= 32'hc633c006;
      fixed_priv_key[1147*32+:32] <= 32'he0e49f91;
      fixed_priv_key[1148*32+:32] <= 32'h5abe3130;
      fixed_priv_key[1149*32+:32] <= 32'h75bd1991;
      fixed_priv_key[1150*32+:32] <= 32'h44585179;
      fixed_priv_key[1151*32+:32] <= 32'h28b3c158;
      fixed_priv_key[1152*32+:32] <= 32'h7b1fe06c;
      fixed_priv_key[1153*32+:32] <= 32'h25351c19;
      fixed_priv_key[1154*32+:32] <= 32'hec8d71cc;
      fixed_priv_key[1155*32+:32] <= 32'he335e6c7;
      fixed_priv_key[1156*32+:32] <= 32'h3ec6fb9b;
      fixed_priv_key[1157*32+:32] <= 32'hdf50fd11;
      fixed_priv_key[1158*32+:32] <= 32'h073233a2;
      fixed_priv_key[1159*32+:32] <= 32'h24eaf3ba;
      fixed_priv_key[1160*32+:32] <= 32'hdb2fe3b3;
      fixed_priv_key[1161*32+:32] <= 32'h9c3dffad;
      fixed_priv_key[1162*32+:32] <= 32'h36a5814e;
      fixed_priv_key[1163*32+:32] <= 32'h5612d611;
      fixed_priv_key[1164*32+:32] <= 32'h65fcabf0;
      fixed_priv_key[1165*32+:32] <= 32'hc9090352;
      fixed_priv_key[1166*32+:32] <= 32'h84c64e59;
      fixed_priv_key[1167*32+:32] <= 32'he78efb1e;
      fixed_priv_key[1168*32+:32] <= 32'h36a3d8b0;
      fixed_priv_key[1169*32+:32] <= 32'h2d8a7358;
      fixed_priv_key[1170*32+:32] <= 32'hc6cba674;
      fixed_priv_key[1171*32+:32] <= 32'h5e2b6d5a;
      fixed_priv_key[1172*32+:32] <= 32'h4a9f2a03;
      fixed_priv_key[1173*32+:32] <= 32'h5d41c771;
      fixed_priv_key[1174*32+:32] <= 32'h69d8c0d4;
      fixed_priv_key[1175*32+:32] <= 32'h142afbf2;
      fixed_priv_key[1176*32+:32] <= 32'haa6d6878;
      fixed_priv_key[1177*32+:32] <= 32'h0a075e68;
      fixed_priv_key[1178*32+:32] <= 32'h6b3136b2;
      fixed_priv_key[1179*32+:32] <= 32'h6c8f1a1e;
      fixed_priv_key[1180*32+:32] <= 32'hfeccde2f;
      fixed_priv_key[1181*32+:32] <= 32'h362e6f6a;
      fixed_priv_key[1182*32+:32] <= 32'h2be773a4;
      fixed_priv_key[1183*32+:32] <= 32'hdd33c7e7;
      fixed_priv_key[1184*32+:32] <= 32'hb58d8af8;
      fixed_priv_key[1185*32+:32] <= 32'h33c46dad;
      fixed_priv_key[1186*32+:32] <= 32'h04bf6a28;
      fixed_priv_key[1187*32+:32] <= 32'h850f8b34;
      fixed_priv_key[1188*32+:32] <= 32'h617bc645;
      fixed_priv_key[1189*32+:32] <= 32'h8c323e30;
      fixed_priv_key[1190*32+:32] <= 32'h9d9f5547;
      fixed_priv_key[1191*32+:32] <= 32'hf6f00366;
      fixed_priv_key[1192*32+:32] <= 32'h5efdf268;
      fixed_priv_key[1193*32+:32] <= 32'he54653f5;
      fixed_priv_key[1194*32+:32] <= 32'hb6e1ead3;
      fixed_priv_key[1195*32+:32] <= 32'h37feaa7e;
      fixed_priv_key[1196*32+:32] <= 32'h4b8f5f5d;
      fixed_priv_key[1197*32+:32] <= 32'h704f5386;
      fixed_priv_key[1198*32+:32] <= 32'h6f7f3937;
      fixed_priv_key[1199*32+:32] <= 32'h7833cd4b;
      fixed_priv_key[1200*32+:32] <= 32'h2e2d9d33;
      fixed_priv_key[1201*32+:32] <= 32'hef331952;
      fixed_priv_key[1202*32+:32] <= 32'hf9202f26;
      fixed_priv_key[1203*32+:32] <= 32'hb88093e9;
      fixed_priv_key[1204*32+:32] <= 32'h42c52c88;
      fixed_priv_key[1205*32+:32] <= 32'hc4f13770;
      fixed_priv_key[1206*32+:32] <= 32'ha7a5a9d7;
      fixed_priv_key[1207*32+:32] <= 32'h4e97d380;
      fixed_priv_key[1208*32+:32] <= 32'h50a1746e;
      fixed_priv_key[1209*32+:32] <= 32'hc52ce536;
      fixed_priv_key[1210*32+:32] <= 32'h84eeb950;
      fixed_priv_key[1211*32+:32] <= 32'h74480adb;
      fixed_priv_key[1212*32+:32] <= 32'h48fd04c8;
      fixed_priv_key[1213*32+:32] <= 32'hd1408de0;
      fixed_priv_key[1214*32+:32] <= 32'h8723ee0c;
      fixed_priv_key[1215*32+:32] <= 32'h67794fc2;
      fixed_priv_key[1216*32+:32] <= 32'h71d9babc;
      fixed_priv_key[1217*32+:32] <= 32'h5947997d;
      fixed_priv_key[1218*32+:32] <= 32'hbb07fbe3;
      fixed_priv_key[1219*32+:32] <= 32'h6d4f3b8b;
      fixed_priv_key[1220*32+:32] <= 32'h81543873;
      fixed_priv_key[1221*32+:32] <= 32'hb8ac2f9a;
      fixed_priv_key[1222*32+:32] <= 32'h5be71610;
      fixed_priv_key[1223*32+:32] <= 32'h8d372482;
    end
    else begin
      fixed_priv_key <= fixed_priv_key;
    end
  end


  // State machine registers with error and timeout handling
  always_ff @(posedge clk or negedge rst_b) begin
    if (!rst_b) begin
      current_state <= IDLE;
      reg_addr_counter <= 10'd0;
      sig_addr_counter <= 11'd0;
      transfer_error <= 1'b0;
    end else begin
      current_state <= next_state;
      
      // 地址计数器更新 - 使用hready_i而非固定1'b1
      if (current_state == WRITE_MSG && hsel_i && hwrite_i && hready_i && hresp_o == 2'b00) begin
        reg_addr_counter <= reg_addr_counter + 10'd1;
      end else if (current_state == WRITE_RND && hsel_i && hwrite_i && hready_i && hresp_o == 2'b00) begin
        reg_addr_counter <= reg_addr_counter + 10'd1;
      end else if (current_state == WRITE_PRIV_KEY && hsel_i && hwrite_i && hready_i && hresp_o == 2'b00) begin
        reg_addr_counter <= reg_addr_counter + 10'd1;
      end else if (current_state == READ_SIGNATURE_WAIT && next_state != READ_SIGNATURE_WAIT) begin
        // 只在读取完成并准备转换到下一个状态时递增计数器
        // 这样可以确保数据读取和计数器递增的正确时序
        // 避免最低位重复读取问题
        sig_addr_counter <= sig_addr_counter + 11'd1;
      end else if (current_state == IDLE) begin
        reg_addr_counter <= 10'd0;
        sig_addr_counter <= 11'd1;
        transfer_error <= 1'b0;
      end
      
      // 错误检测
      if (hresp_o == 1'b1) begin // 检测到AHB错误响应
        transfer_error <= 1'b1;
      end
      
    end
  end

  // Address and data bus control - 添加寄存器延迟以匹配AHB协议时序
  reg [31:0] hwdata_i_reg;
  always_ff @(posedge clk or negedge rst_b) begin
    if (!rst_b) begin
      hwdata_i_reg <= 32'h0;
    end else begin
      // 预加载下一个数据，以便与地址同步
      case (current_state)
        WRITE_MSG: begin
          hwdata_i_reg <= msg_in[(reg_addr_counter * 32) +: 32];
        end
        
        WRITE_RND: begin
          hwdata_i_reg <= sign_rnd_in[((reg_addr_counter - 16) * 32) +: 32];
        end
        
        WRITE_PRIV_KEY: begin
          hwdata_i_reg <= fixed_priv_key[((reg_addr_counter - 24) * 32) +: 32];
        end

        START_SIGN: begin
          hwdata_i_reg <= 3'b010;
        end

        
        default: begin
          hwdata_i_reg <= 32'h0;
        end
      endcase
    end
  end
  
  always_comb begin
    haddr_i = {AHB_ADDR_WIDTH{1'b0}};
    hwdata_i = hwdata_i_reg; // 使用延迟一拍的数据
    
    case (current_state)
      WRITE_MSG: begin
        haddr_i = 32'h00000098 + (reg_addr_counter * 4); // MLDSA_MSG register start address
      end
      
      WRITE_RND: begin
        haddr_i = 32'h00000078 + ((reg_addr_counter - 16) * 4); // MLDSA_SIGN_RND register start address
      end
      
      WRITE_PRIV_KEY: begin
        haddr_i = 32'h00006000 + ((reg_addr_counter - 24) * 4); // MLDSA_PRIVKEY_IN register start address
      end
      
      START_SIGN: begin
        haddr_i = 32'h00000010; // MLDSA_CTRL register address (matches testbench)
      end

      START_READ_SIGNATURE:begin
        haddr_i = 32'h00002000; // 从签名的第一个地址开始读取，此时sig_addr_counter为0
      end
      
      READ_SIGNATURE: begin
        haddr_i = 32'h00002000 + (sig_addr_counter * 4); // MLDSA_SIGNATURE register start address (matches testbench)
      end
      
      READ_SIGNATURE_WAIT: begin
        // 在等待状态保持相同的地址，这样不会发送新的读请求
        haddr_i = 32'h00002000 + (sig_addr_counter * 4);
      end
      
      default: begin
        haddr_i = {AHB_ADDR_WIDTH{1'b0}};
        hwdata_i = {AHB_DATA_WIDTH{1'b0}};
      end
    endcase
  end

  // State machine next state logic
  always_comb begin
    next_state = current_state;
    
    case (current_state)
      IDLE: begin
        if (sign_start) begin
          next_state = WRITE_MSG;
        end else begin
          next_state = IDLE;
        end
      end
      
      WRITE_MSG: begin
        if (reg_addr_counter == 'd15 && hreadyout_o && hsel_i) begin
          next_state = WRITE_RND;
        end else begin
          next_state = WRITE_MSG;
        end
      end
      
      WRITE_RND: begin
        if (reg_addr_counter == 'd23 && hreadyout_o && hsel_i) begin
          next_state = WRITE_PRIV_KEY;
        end else begin
          next_state = WRITE_RND;
        end
      end
      
      WRITE_PRIV_KEY: begin
        if (reg_addr_counter == 'd1247 && hreadyout_o && hsel_i) begin
          next_state = START_SIGN;
        end else begin
          next_state = WRITE_PRIV_KEY;
        end
      end
      
      START_SIGN: begin
        if (hreadyout_o && hsel_i && busy) begin
          next_state = WAIT_SIGN;
        end else begin
          next_state = START_SIGN;
        end
      end
      
      WAIT_SIGN: begin
        // Wait for busy signal to go low, which indicates completion
        if (!busy) begin
          next_state = START_READ_SIGNATURE;
        end else begin
          next_state = WAIT_SIGN;
        end
      end

      START_READ_SIGNATURE: begin
        next_state = READ_SIGNATURE;
      end
      
      READ_SIGNATURE: begin
        // 发送读请求，然后转到等待状态
        next_state = READ_SIGNATURE_WAIT;
      end
      
      READ_SIGNATURE_WAIT:begin
        // 等待hreadyout_o有效，表示数据已准备好
        if (hreadyout_o && hsel_i) begin
          if (sig_addr_counter == 11'd1157 && hreadyout_o) begin
            // 已经读取了1157个地址（0-1156），完成签名读取
            next_state = DONE;
          end else if(hreadyout_o) begin
            next_state = READ_SIGNATURE;
          end
        end else begin
          next_state = READ_SIGNATURE_WAIT;
        end
      end
      
      DONE: begin
        next_state = IDLE;
      end
      
      default: begin
        next_state = IDLE;
      end
    endcase
  end

  // Signature result reading logic
  always_ff @(posedge clk or negedge rst_b) begin
    if (!rst_b) begin
      signature_out <= {37024{1'b0}};
    end else if (current_state == READ_SIGNATURE_WAIT && hreadyout_o && hsel_i && !hwrite_i) begin
      // 在等待状态读取数据，此时数据已经可用
      // 使用sig_addr_counter作为索引，因为计数器现在只在状态转换时递增
      // 这样可以确保每个地址的数据只被写入一次
      signature_out[(sig_addr_counter-1) * 32 +: 32] <= hrdata_o[31:0];
    end
  end
  
  always_ff @(posedge clk or negedge rst_b) begin
    if (!rst_b) begin
      sign_done <= 1'b0;
      sign_error <= 1'b0;
      error_code <= 16'd0;
    end else begin
      // 重置done信号
      sign_done <= 1'b0;
      
      // 错误信号更新 - 考虑多种错误情况
      sign_error <= transfer_error || error_intr;
      
      // 错误代码设置
      if (transfer_error) begin
        error_code <= 16'd1; // 传输错误
      end else if (error_intr) begin
        error_code <= 16'd2; // 内部错误中断
      end else if (current_state == DONE) begin
        error_code <= 16'd0; // 无错误
      end
      
      // 完成信号只在正常完成或错误完成时设置
      if (current_state == DONE) begin
        sign_done <= 1'b1;
      end
    end
  end

  // Memory interface
  abr_mem_if mem_if ();

  // Memory model instance
  memory_model mem_model (
    .clk(clk),
    .rst_b(rst_b),
    .mem_if(mem_if.resp)
  );

  // ABR top module instance
  abr_top #(
    .MASKING_EN(MASKING_EN),
    .SRAM_LATENCY(SRAM_LATENCY),
    .AHB_ADDR_WIDTH(AHB_ADDR_WIDTH),
    .AHB_DATA_WIDTH(AHB_DATA_WIDTH),
    .CLIENT_DATA_WIDTH(CLIENT_DATA_WIDTH)
  ) u_abr_top (
    .clk(clk),
    .rst_b(rst_b),
    `ifdef RV_FPGA_SCA
    .NTT_trigger(NTT_trigger),
    .PWM_trigger(PWM_trigger),
    .PWA_trigger(PWA_trigger),
    .INTT_trigger(INTT_trigger),
    `endif
    .haddr_i(haddr_i),
    .hwdata_i(hwdata_i),
    .hsel_i(hsel_i),
    .hwrite_i(hwrite_i),
    .hready_i(hready_i),
    .htrans_i(htrans_i),
    .hsize_i(hsize_i),
    .hresp_o(hresp_o),
    .hreadyout_o(hreadyout_o),
    .hrdata_o(hrdata_o),
    .abr_memory_export(mem_if.req),
    .debugUnlock_or_scan_mode_switch(0),
    .error_intr(error_intr),
    .notif_intr(notif_intr),
    .busy_o(busy)
  );

endmodule

// Simple memory model for ABR module (ML-DSA Signature only)
module memory_model (
  input logic clk,
  input logic rst_b,
  abr_mem_if.resp mem_if
);

  import abr_params_pkg::*;
  import abr_ctrl_pkg::*;

  // Memory arrays with correct parameters from packages
  (* ram_style = "block" *)logic [ABR_MEM_INST0_DATA_W-1:0] mem_inst0_bank0 [0:ABR_MEM_INST0_DEPTH-1];
  (* ram_style = "block" *)logic [ABR_MEM_INST0_DATA_W-1:0] mem_inst0_bank1 [0:ABR_MEM_INST0_DEPTH-1];
  (* ram_style = "block" *)logic [ABR_MEM_INST1_DATA_W-1:0] mem_inst1 [0:ABR_MEM_INST1_DEPTH-1];
  (* ram_style = "block" *)logic [ABR_MEM_INST2_DATA_W-1:0] mem_inst2 [0:ABR_MEM_INST2_DEPTH-1];
  (* ram_style = "block" *)logic [ABR_MEM_INST3_DATA_W-1:0] mem_inst3 [0:ABR_MEM_INST3_DEPTH-1];
  (* ram_style = "block" *)logic [SK_MEM_BANK_DATA_W-1:0] sk_mem_bank0 [0:SK_MEM_BANK_DEPTH-1];
  (* ram_style = "block" *)logic [SK_MEM_BANK_DATA_W-1:0] sk_mem_bank1 [0:SK_MEM_BANK_DEPTH-1];
  (* ram_style = "block" *)logic [SIG_Z_MEM_DATA_W-1:0] sig_z_mem [0:SIG_Z_MEM_DEPTH-1];
  (* ram_style = "block" *)logic [PK_MEM_DATA_W-1:0] pk_mem [0:PK_MEM_DEPTH-1];
  (* ram_style = "block" *)logic [ABR_MEM_W1_DATA_W-1:0] w1_mem [0:ABR_MEM_W1_DEPTH-1];

  // Memory control logic
  always_ff @(posedge clk) begin
      if (mem_if.w1_mem_we_i) begin
        w1_mem[mem_if.w1_mem_waddr_i] <= mem_if.w1_mem_wdata_i;
      end
      if (mem_if.w1_mem_re_i) begin
        mem_if.w1_mem_rdata_o <= w1_mem[mem_if.w1_mem_raddr_i];
      end
      
      // mem_inst0_bank0
      if (mem_if.mem_inst0_bank0_we_i) begin
        mem_inst0_bank0[mem_if.mem_inst0_bank0_waddr_i] <= mem_if.mem_inst0_bank0_wdata_i;
      end
      if (mem_if.mem_inst0_bank0_re_i) begin
        mem_if.mem_inst0_bank0_rdata_o <= mem_inst0_bank0[mem_if.mem_inst0_bank0_raddr_i];
      end

      // mem_inst0_bank1
      if (mem_if.mem_inst0_bank1_we_i) begin
        mem_inst0_bank1[mem_if.mem_inst0_bank1_waddr_i] <= mem_if.mem_inst0_bank1_wdata_i;
      end
      if (mem_if.mem_inst0_bank1_re_i) begin
        mem_if.mem_inst0_bank1_rdata_o <= mem_inst0_bank1[mem_if.mem_inst0_bank1_raddr_i];
      end

      // mem_inst1 (no bank0/bank1 suffix in the interface)
      if (mem_if.mem_inst1_we_i) begin
        mem_inst1[mem_if.mem_inst1_waddr_i] <= mem_if.mem_inst1_wdata_i;
      end
      if (mem_if.mem_inst1_re_i) begin
        mem_if.mem_inst1_rdata_o <= mem_inst1[mem_if.mem_inst1_raddr_i];
      end

      // mem_inst2 (no bank0/bank1 suffix in the interface)
      if (mem_if.mem_inst2_we_i) begin
        mem_inst2[mem_if.mem_inst2_waddr_i] <= mem_if.mem_inst2_wdata_i;
      end
      if (mem_if.mem_inst2_re_i) begin
        mem_if.mem_inst2_rdata_o <= mem_inst2[mem_if.mem_inst2_raddr_i];
      end

      // mem_inst3 (no bank0/bank1 suffix in the interface)
      if (mem_if.mem_inst3_we_i) begin
        mem_inst3[mem_if.mem_inst3_waddr_i] <= mem_if.mem_inst3_wdata_i;
      end
      if (mem_if.mem_inst3_re_i) begin
        mem_if.mem_inst3_rdata_o <= mem_inst3[mem_if.mem_inst3_raddr_i];
      end

      // sk_mem_bank0
      if (mem_if.sk_mem_bank0_we_i) begin
        sk_mem_bank0[mem_if.sk_mem_bank0_waddr_i] <= mem_if.sk_mem_bank0_wdata_i;
      end
      if (mem_if.sk_mem_bank0_re_i) begin
        mem_if.sk_mem_bank0_rdata_o <= sk_mem_bank0[mem_if.sk_mem_bank0_raddr_i];
      end

      // sk_mem_bank1
      if (mem_if.sk_mem_bank1_we_i) begin
        sk_mem_bank1[mem_if.sk_mem_bank1_waddr_i] <= mem_if.sk_mem_bank1_wdata_i;
      end
      if (mem_if.sk_mem_bank1_re_i) begin
        mem_if.sk_mem_bank1_rdata_o <= sk_mem_bank1[mem_if.sk_mem_bank1_raddr_i];
      end

      // sig_z_mem (with byte enable support)
      if (mem_if.sig_z_mem_we_i) begin
        // For byte-enable memory, we need to handle wstrobe
        for (int i = 0; i < SIG_Z_MEM_WSTROBE_W; i++) begin
          if (mem_if.sig_z_mem_wstrobe_i[i]) begin
            sig_z_mem[mem_if.sig_z_mem_waddr_i][i*8 +: 8] <= mem_if.sig_z_mem_wdata_i[i*8 +: 8];
          end
        end
      end
      if (mem_if.sig_z_mem_re_i) begin
        mem_if.sig_z_mem_rdata_o <= sig_z_mem[mem_if.sig_z_mem_raddr_i];
      end

      // pk_mem (with byte enable support)
      if (mem_if.pk_mem_we_i) begin
        // For byte-enable memory, we need to handle wstrobe
        for (int i = 0; i < PK_MEM_WSTROBE_W; i++) begin
          if (mem_if.pk_mem_wstrobe_i[i]) begin
            pk_mem[mem_if.pk_mem_waddr_i][i*8 +: 8] <= mem_if.pk_mem_wdata_i[i*8 +: 8];
          end
        end
      end
      if (mem_if.pk_mem_re_i) begin
        mem_if.pk_mem_rdata_o <= pk_mem[mem_if.pk_mem_waddr_i];
      end
end



endmodule