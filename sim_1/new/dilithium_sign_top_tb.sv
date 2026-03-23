`timescale 1ns / 1ps

module dilithium_sign_top_tb;
  
  // 时钟和复位信号
  logic clk;
  logic rst_b;
  
  // 输入信号
  logic sign_start;
  logic [511:0] msg_in;
  logic [255:0] sign_rnd_in;
  
  // 输出信号
  logic [15:0] error_code;
  logic sign_done;
  logic sign_error;
  logic [37023:0] signature_out;
  logic busy;
  
  // 实例化被测模块
  dilithium_sign_top #(
    .MASKING_EN(0),       // 启用掩码
    .SRAM_LATENCY(1),     // SRAM读取延迟为1个周期
    .AHB_ADDR_WIDTH(32),  // AHB地址总线宽度32位
    .AHB_DATA_WIDTH(32),  // AHB数据总线宽度32位
    .CLIENT_DATA_WIDTH(32) // 客户端数据宽度32位
  ) u_dilithium_sign_top (
    .clk(clk),
    .rst_b(rst_b),
    .sign_start(sign_start),
    .msg_in(msg_in),
    .sign_rnd_in(sign_rnd_in),
    .error_code(error_code),
    .sign_done(sign_done),
    .sign_error(sign_error),
    .signature_out(signature_out),
    .busy(busy)
  );
  
  // 时钟生成
  initial begin
    clk = 0;
    forever #5 clk = ~clk;  // 100MHz时钟
  end
  
  // 测试向量
  initial begin
    // 初始复位
    rst_b = 0;
    sign_start = 0;
    msg_in = 512'd0;
    sign_rnd_in = 256'd0;
    
    // 等待复位释放
    #100 rst_b = 1;
    
    // 设置测试消息和随机数
    // 这里使用简单的测试向量，实际应用中应使用更有意义的值
    msg_in = 512'h0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF;
    sign_rnd_in = 256'hA1B2C3D4E5F60718293A4B5C6D7E8F90A1B2C3D4E5F60718293A4B5C6D7E8F90;
    
    // 等待一些时钟周期确保系统稳定
    #20;
    
    $display("Starting signing process...");
    // 启动签名过程
    sign_start = 1;
    #10 sign_start = 0;  // 保持一个时钟周期的高电平
    
    // 等待签名完成或出错
    $display("Waiting for signing to complete...");
    wait(sign_done || sign_error);
    
    // 检查结果
    if (sign_error) begin
      $display("Error: Signing process failed, error code = %h", error_code);
    end else begin
      $display("Success: Signing process completed");
      $display("Error code = %h", error_code);
      
      // 打印部分签名结果到终端
      $display("Signature output (first 256 bits): %h", signature_out[37023:36768]);
      $display("Signature output (last 256 bits): %h", signature_out[255:0]);
      
      // 将完整签名结果输出到文件（使用最基本的Verilog语法）
      $display("Writing complete signature output to file...");
      
      // 打开文件用于写入 - 使用$fopen返回文件句柄（在基本Verilog中是数字）
      $fdisplay($fopen("signature_output.txt", "w"), "Dilithium Signature Output");
      $fdisplay($fopen("signature_output.txt", "a"), "==========================");
      $fdisplay($fopen("signature_output.txt", "a"), "Total bits: 37024");
      $fdisplay($fopen("signature_output.txt", "a"), "");
      $fdisplay($fopen("signature_output.txt", "a"), "Complete signature output:");
      
      // 使用最基本的方法写入部分数据（避免复杂循环）
      // 写入第一部分（最高位）
      $fdisplay($fopen("signature_output.txt", "a"), "Bits [37023:36768]: %h", signature_out[37023:36768]);
      
      // 写入最后一部分（最低位）
      $fdisplay($fopen("signature_output.txt", "a"), "Bits [255:0]: %h", signature_out[255:0]);
      
      // 写入紧凑格式的完整数据
      $fdisplay($fopen("signature_output.txt", "a"), "");
      $fdisplay($fopen("signature_output.txt", "a"), "Compact format (hex):");
      $fdisplay($fopen("signature_output.txt", "a"), "%h", signature_out);
      
      // 关闭文件（可选，有些编译器会自动关闭）
      $display("Signature output written to 'signature_output.txt'");
      
      // 验证签名长度是否正确
      if (signature_out !== 37024'd0) begin
        $display("Signature content is not zero, initial verification passed");
      end else begin
        $display("Warning: Signature content is all zeros");
      end
    end
    
    // 等待一段时间后结束仿真
    #100;
    $finish;
  end
  
  
  
endmodule