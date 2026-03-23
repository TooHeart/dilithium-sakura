`timescale 1ns / 1ps

// SPDX-License-Identifier: Apache-2.0
// MLDSA Signature Generation Test File
module abr_top_sign_test;
  // Clock and reset signals
  reg clk_tb;
  reg rst_b_tb;
  
  // Initialize reset signal to 0
  initial begin
    rst_b_tb <= 0;
  end
  
  // AHB interface signals
  reg [31:0] haddr_i_tb;
  reg [2:0] hsize_i_tb;
  reg [1:0] htrans_i_tb;
  reg hwrite_i_tb;
  reg hready_i_tb;
  reg hsel_i_tb;
  reg [31:0] hwdata_i_tb;
  wire [31:0] hrdata_o_tb;
  wire hreadyout_o_tb;
  wire hresp_o_tb;
  
  // Output signals
  wire busy_o_tb;
  wire error_intr_tb;
  wire notif_intr_tb;
  
  // Other signals
  reg debugUnlock_or_scan_mode_switch_tb;
  
  // Instantiate memory interface
  abr_mem_if mem_if();
  
  // Memory model instance to provide actual memory storage
  memory_model mem_model (
    .clk(clk_tb),
    .rst_b(rst_b_tb),
    .mem_if(mem_if.resp)
  );
  
  // Clock generation
  always begin
    #5 clk_tb = ~clk_tb;
  end
  
  // Instantiate DUT
  abr_top dut (
    .clk(clk_tb),
    .rst_b(rst_b_tb),
    .haddr_i(haddr_i_tb),
    .hsize_i(hsize_i_tb),
    .htrans_i(htrans_i_tb),
    .hwrite_i(hwrite_i_tb),
    .hready_i(hready_i_tb),
    .hsel_i(hsel_i_tb),
    .hwdata_i(hwdata_i_tb),
    .hrdata_o(hrdata_o_tb),
    .hreadyout_o(hreadyout_o_tb),
    .hresp_o(hresp_o_tb),
    .busy_o(busy_o_tb),
    .error_intr(error_intr_tb),
    .notif_intr(notif_intr_tb),
    .debugUnlock_or_scan_mode_switch(debugUnlock_or_scan_mode_switch_tb),
    .abr_memory_export(mem_if.req)
  );
  
  // AHB write operation task
  task write_ahb;
    input [31:0] address;
    input [31:0] data;
    begin
      // Address phase
      @(posedge clk_tb);
      haddr_i_tb      <= address;
      hsize_i_tb      <= 3'b010; // 32位数据 (8字节)
      htrans_i_tb     <= 2'b10;  // 非连续传输
      hwrite_i_tb     <= 1'b1;   // 写操作
      hready_i_tb     <= 1'b1;   // 主机准备好
      hwdata_i_tb     <= data; // 32位
      hsel_i_tb       <= 1'b1;   // 选择设备
      
      // Wait for address phase completion
      @(posedge clk_tb);
      htrans_i_tb     <= 2'b00;  // 空闲状态
      
      // Data phase - slave processes write
      @(posedge clk_tb);
      
      // End transaction
      @(posedge clk_tb);
      hsel_i_tb       <= 1'b0;   // 取消选择设备
    end
  endtask
  
  // AHB read operation task
  task read_ahb;
    input [31:0] address;
    output [31:0] data;
    begin
      // 地址阶段
      @(posedge clk_tb);
      haddr_i_tb      <= address;
      hsize_i_tb      <= 3'b010; // 32位数据
      htrans_i_tb     <= 2'b10;  // 非连续传输
      hwrite_i_tb     <= 1'b0;   // 读操作
      hready_i_tb     <= 1'b1;   // 主机准备好
      hsel_i_tb       <= 1'b1;   // 选择设备
      
      // 等待地址阶段完成
      @(posedge clk_tb);
      htrans_i_tb     <= 2'b00;  // 空闲状态
      
      // Data phase - wait for slave to be ready and data to stabilize
      @(posedge clk_tb);
      // At this point, the slave should have processed the address and data is ready
      data            <= hrdata_o_tb;        // 高32位有效
      
      // 结束传输
      @(posedge clk_tb);
      hsel_i_tb       <= 1'b0;   // 取消选择设备
    end
  endtask
  
    // AHB read operation task
  task read_ahb_mem;
    input [31:0] address;
    output [31:0] data;
    begin
      // 地址阶段
      @(posedge clk_tb);
      haddr_i_tb      <= address;
      hsize_i_tb      <= 3'b010; // 32位数据
      htrans_i_tb     <= 2'b10;  // 非连续传输
      hwrite_i_tb     <= 1'b0;   // 读操作
      hready_i_tb     <= 1'b1;   // 主机准备好
      hsel_i_tb       <= 1'b1;   // 选择设备
      
      // 等待地址阶段完成
      @(posedge clk_tb);
      htrans_i_tb     <= 2'b00;  // 空闲状态
      
      // Data phase - wait for slave to be ready and data to stabilize
      @(posedge clk_tb);
      @(posedge clk_tb);
      // At this point, the slave should have processed the address and data is ready
      data            <= hrdata_o_tb;        // 高32位有效
      
      // 结束传输
      @(posedge clk_tb);
      hsel_i_tb       <= 1'b0;   // 取消选择设备
    end
  endtask
  

  logic [31:0] status_reg;
  
  // Test example data - can be replaced with real key and message data in actual use
  // Private key example data (1224 32-bit words)
  logic [31:0] privkey_example[1223:0];
  // Message example data (16 32-bit words)
  logic [31:0] message_example[15:0];
  // Random number example data (8 32-bit words)
  logic [31:0] sign_rnd_example[7:0];
  logic [31:0] valid_sk_data;
  logic [2:0] valid_3bit_val;
  
  // 从文件读取私钥的任务
  task read_private_key_from_file;
    input string filename;
    output logic [31:0] key_data[1223:0];
    integer file, scan_result;
    reg [31:0] value;
    string line;
    begin
      $display("\n=== Reading private key from file: %s ===", filename);
      
      // 打开文件
      file = $fopen(filename, "r");
      if (file == 0) begin
        $display("Error: Could not open private key file: %s", filename);
        return;
      end
      
      // 读取文件中的每一行
      for (int i = 0; i < 1224; i++) begin
        // 尝试读取格式: "sk_reg[xxx]: 0xYYYYYYYY"
        scan_result = $fscanf(file, "sk_reg[%d]: 0x%h", value, value);
        
        // 如果标准格式读取失败，尝试读取整行然后解析
        if (scan_result != 2) begin
          $fgets(line, file);
          // 尝试从行中提取十六进制值
          scan_result = $sscanf(line, "sk_reg[%d]: 0x%h", value, value);
          if (scan_result != 2) begin
            $display("Warning: Could not parse line for index %d: %s", i, line);
            key_data[i] = 0;
            continue;
          end
        end
        
        key_data[i] = value;
        
        // 只显示部分读取信息以避免过多输出
        if (i % 100 == 0 || i == 1223) begin
          $display("Read private key[%0d]: 0x%08h", i, key_data[i]);
        end
      end
      
      $fclose(file);
      $display("Private key reading from file completed");
    end
  endtask
  
  // Initialize example data
  initial begin
    // 先读取文件中的私钥数据
    read_private_key_from_file("D:/ZGCLAB/project/DILITHIUM-FPGA/dilithium-sakura/private_key_bytes.txt", privkey_example);
    
    for (int i = 0; i < 16; i++) begin
      message_example[i] = 32'hFEEDFACE + i;
    end
    
    for (int i = 0; i < 8; i++) begin
      sign_rnd_example[i] = 32'hCAFEBABE + i;
    end
  end
  
  // Main test flow
  initial begin
    // Initialize signals
    clk_tb                        <= 0;
    rst_b_tb                      <= 0;
    haddr_i_tb                    <= 0;
    hsize_i_tb                    <= 3'b010;
    htrans_i_tb                   <= 2'b00;
    hwrite_i_tb                   <= 0;
    hready_i_tb                   <= 0;
    hsel_i_tb                     <= 0;
    hwdata_i_tb                   <= 0;
    debugUnlock_or_scan_mode_switch_tb <= 0;
    
    // Reset DUT
    $display("=== Starting system reset ===");
    #20 rst_b_tb <= 0;     // Assert reset
    #100 rst_b_tb <= 1;    // Deassert reset
    #100;                  // Wait enough time for module to stabilize
    $display("=== System reset completed ===");
    
    $display("\n=== MLDSA signature generation test started ===");
    
    // 1. Check if module is ready
    $display("\nChecking if module is ready...");
    read_ahb(32'h0014, status_reg); // MLDSA_STATUS register address is 0x0014
    $display("MLDSA_STATUS = %h", status_reg);
    
    // Wait for module to be ready
    while (status_reg[0] !== 1'b1) begin // Check READY bit (bit 0)
        $display("Module not ready, waiting...");
        #1000; // Wait 1000 clock cycles
        read_ahb(32'h0014, status_reg);
        $display("MLDSA_STATUS = %h", status_reg);
    end
    $display("Module is ready!");
    
    // 2. Write private key (starting from address 0x6000, this is the private key input area)
    $display("\nWriting private key...");
    // Write complete 1224 32-bit word private key
    for (int i = 0; i < 1224; i++) begin
      write_ahb(32'h6000 + i*4, privkey_example[i]);
      // Only display some write information to avoid excessive output
      if (i % 100 == 0 || i == 1223) begin
        $display("Writing private key[%0d]: 0x%08h", i, privkey_example[i]);
      end
    end
    $display("Private key writing completed, wrote 1224 32-bit words (4896 bytes)");
    
    // 3. Write message to be signed (16 32-bit registers, starting from address 0x0098)
    $display("\nWriting message to be signed...");
    for (int i = 0; i < 16; i++) begin
      write_ahb(32'h0098 + i*4, message_example[i]);
      $display("Writing message[%0d]: 0x%08h", i, message_example[i]);
    end
    
    // 4. Write signature random numbers (8 32-bit registers, starting from address 0x0078)
    $display("\nWriting signature random numbers...");
    for (int i = 0; i < 8; i++) begin
      write_ahb(32'h0078 + i*4, sign_rnd_example[i]);
      $display("Writing random number[%0d]: 0x%08h", i, sign_rnd_example[i]);
    end
    
    
    // 5和6与密钥生成相关。执行签名时可以不传入5和6
    // 5. Write entropy values to ABR_ENTROPY registers (starting from address 0x18, 16 32-bit registers)
    $display("\nWriting entropy values to ABR_ENTROPY registers...");
    for (int i = 0; i < 16; i++) begin
      write_ahb(32'h0018 + i*4, 32'h12345678 + i); // Write example entropy values
      if (i % 4 == 0 || i == 15) begin
        $display("Writing ABR_ENTROPY[%0d]: 0x%08h", i, 32'h12345678 + i);
      end
    end
    
    // 5.1 Write seed values to MLDSA_SEED registers (starting from address 0x0058, 8 32-bit registers)
    $display("\nWriting seed values to MLDSA_SEED registers...");
    for (int i = 0; i < 8; i++) begin
      write_ahb(32'h0058 + i*4, 32'h5A5A5A5A + i); // Write example seed values
      $display("Writing MLDSA_SEED[%0d]: 0x%08h", i, 32'h5A5A5A5A + i);
    end
    
    // 6. Start MLDSA signature generation
    $display("\nStarting MLDSA signature generation command...");
    write_ahb(32'h0010, 3'b010); // MLDSA_CTRL.CTRL = 3'b010 (SIGN)， 001 keygen , 100 keygen+sign
    $display("MLDSA signature generation command sent, waiting for completion...");
    
    // 6. Wait for signature generation to complete
    $display("\nWaiting for busy_o to become high...");
    wait (busy_o_tb === 1'b1);
    $display("Detected busy_o high, signature generation started executing...");
    
    $display("Waiting for busy_o to become low...");
    wait (busy_o_tb === 1'b0);
    $display("Detected busy_o low, signature generation completed!");
    
    // Check for errors
    if (error_intr_tb) begin
      $display("\nError: Error occurred during signature generation!");
    end
    
    // 7. Read status register
    read_ahb(32'h0014, status_reg);
    $display("\nFinal MLDSA_STATUS = %h", status_reg);
    
    // 8. Read generated signature (starting from address 0x2000)
    $display("\n=== Generated signature (first 16 32-bit words) ===");
    for (int i = 0; i < 16; i++) begin
      reg [31:0] signature_word;
      read_ahb_mem(32'h2000 + i*4, signature_word);
      $display("Signature[%0d]: 0x%08h", i, signature_word);
    end
    
    // Check if signature generation was successful based on VALID bit
    if (status_reg[1] === 1'b1) begin
      $display("\n? Signature generation successful!");
    end else begin
      $display("\n? Signature generation failed!");
    end
    
    $display("\n=== MLDSA signature generation test completed ===");
    //read_all_privkey_bytes();

    // End test
    $finish;
  end
  
  // Monitor interrupt signals
  always @(posedge error_intr_tb) begin
    $display("ERROR_INTR interrupt detected!");
  end

  always @(posedge notif_intr_tb) begin
    $display("NOTIF_INTR interrupt detected!");
  end
  
  // Memory monitoring for sk_mem_bank0
  // Monitor write operations to sk_mem_bank0
  // always @(posedge clk_tb) begin
  //   if (dut.abr_memory_export.sk_mem_bank0_we_i) begin
  //     $display("Time=%0t: sk_mem_bank0 WRITE addr=0x%0h data=0x%0h", 
  //              $time, dut.abr_memory_export.sk_mem_bank0_waddr_i, dut.abr_memory_export.sk_mem_bank0_wdata_i);
  //   end
    
  //   if (dut.abr_memory_export.sk_mem_bank0_re_i) begin
  //     $display("Time=%0t: sk_mem_bank0 READ addr=0x%0h data=0x%0h", 
  //              $time, dut.abr_memory_export.sk_mem_bank0_raddr_i, dut.abr_memory_export.sk_mem_bank0_rdata_o);
  //   end
  // end
    // Task to read all private key bytes
  task read_all_privkey_bytes;
    reg [31:0] sk_word;
    integer file;
    
    begin
      $display("\n=== Reading all private key bytes ===");
      $display("Manually unlocking mldsa_privkey_lock for simulation...");
      //dut.abr_ctrl_inst.mldsa_privkey_lock <= 1'b0;
      #10; // 给一点延迟确保锁状态更新

      // Open file for writing private key bytes
      file = $fopen("private_key_bytes.txt", "w");
      if (file == 0) begin
        $display("Error: Could not open file for writing private key bytes");
        return;
      end
      
      // Read private key register portion (first 32 words)
      $display("Reading private key register portion (1224 words)");
      for (int i = 0; i < 1224; i++) begin
        read_ahb_mem(32'h4000 + i*4, sk_word);
        $fdisplay(file, "sk_reg[%0d]: 0x%08h", i, sk_word);
        end
      $fclose(file);
      $display("Private key reading completed, data saved to private_key_bytes.txt");

      end
      
  endtask
  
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
  logic [ABR_MEM_INST0_DATA_W-1:0] mem_inst0_bank0 [0:ABR_MEM_INST0_DEPTH-1];
  logic [ABR_MEM_INST0_DATA_W-1:0] mem_inst0_bank1 [0:ABR_MEM_INST0_DEPTH-1];
  logic [ABR_MEM_INST1_DATA_W-1:0] mem_inst1 [0:ABR_MEM_INST1_DEPTH-1];
  logic [ABR_MEM_INST2_DATA_W-1:0] mem_inst2 [0:ABR_MEM_INST2_DEPTH-1];
  logic [ABR_MEM_INST3_DATA_W-1:0] mem_inst3 [0:ABR_MEM_INST3_DEPTH-1];
  logic [SK_MEM_BANK_DATA_W-1:0] sk_mem_bank0 [0:SK_MEM_BANK_DEPTH-1];
  logic [SK_MEM_BANK_DATA_W-1:0] sk_mem_bank1 [0:SK_MEM_BANK_DEPTH-1];
  logic [SIG_Z_MEM_DATA_W-1:0] sig_z_mem [0:SIG_Z_MEM_DEPTH-1];
  logic [PK_MEM_DATA_W-1:0] pk_mem [0:PK_MEM_DEPTH-1];
  logic [ABR_MEM_W1_DATA_W-1:0] w1_mem [0:ABR_MEM_W1_DEPTH-1];

  // Memory control logic
  always_ff @(posedge clk or negedge rst_b) begin
    if (!rst_b) begin
      // Reset all memory regions
      foreach (mem_inst0_bank0[i]) mem_inst0_bank0[i] <= 0;
      foreach (mem_inst0_bank1[i]) mem_inst0_bank1[i] <= 0;
      foreach (mem_inst1[i]) mem_inst1[i] <= 0;
      foreach (mem_inst2[i]) mem_inst2[i] <= 0;
      foreach (mem_inst3[i]) mem_inst3[i] <= 0;
      foreach (sk_mem_bank0[i]) sk_mem_bank0[i] <= 0;
      foreach (sk_mem_bank1[i]) sk_mem_bank1[i] <= 0;
      foreach (sig_z_mem[i]) sig_z_mem[i] <= 0;
      foreach (pk_mem[i]) pk_mem[i] <= 0;
      foreach (w1_mem[i]) w1_mem[i] <= 0;
    end else begin
      // Implement read/write operations for all memory regions defined in abr_mem_if.sv
      
      // w1_mem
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
  end


endmodule