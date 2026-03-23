`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 2025/11/14 18:00:00
// Design Name: 
// Module Name: tb_CHIP_SASEBO_GIII_DILITHIUM
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: Testbench for Dilithium signature accelerator on SAKURA-GIII
// 
// Dependencies: 
// 
// Revision: 0.01 - Testbench for Dilithium signature with complete data flow
// Additional Comments: 
// 
//////////////////////////////////////////////////////////////////////////////////

module tb_CHIP_SASEBO_GIII_DILITHIUM();

    // Test parameters
    parameter CLK_PERIOD = 20; // 50 MHz clock
    
    // Local bus signals
    reg [15:0]  lbus_di_a;
    wire [15:0] lbus_do;
    reg         lbus_wrn, lbus_rdn;
    reg         lbus_clkn, lbus_rstn;
    
    // GPIO and LED outputs
    wire        gpio_startn, gpio_endn, gpio_exec;
    wire [9:0]  led;
    
    // Test vectors
    reg [511:0] test_message;
    reg [255:0] test_random;
    reg [255:0] signature_result;
    
    // Test control signals
    reg         test_done;
    reg [31:0]  cycle_count;
    
    // Instantiate DUT
    CHIP_SASEBO_GIII_DILITHIUM dut (
        .lbus_di_a(lbus_di_a),
        .lbus_do(lbus_do),
        .lbus_wrn(lbus_wrn),
        .lbus_rdn(lbus_rdn),
        .lbus_clkn(lbus_clkn),
        .lbus_rstn(lbus_rstn),
        .gpio_startn(gpio_startn),
        .gpio_endn(gpio_endn),
        .gpio_exec(gpio_exec),
        .led(led)
    );
    
    // Generate local bus clock
    initial begin
        lbus_clkn = 1'b0;
        forever #(CLK_PERIOD/2) lbus_clkn = ~lbus_clkn;
    end
    
    // Generate reset
    initial begin
        lbus_rstn = 1'b0;
        #(CLK_PERIOD * 10);
        lbus_rstn = 1'b1;
    end
    
    // Initialize test vectors
    initial begin
        // Initialize test message (512 bits)
        test_message = 512'h0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF;
        
        // Initialize test random number (256 bits)
        test_random = 256'hA1B2C3D4E5F60718293A4B5C6D7E8F90A1B2C3D4E5F60718293A4B5C6D7E8F90;
        
        // Initialize test control signals
        test_done = 1'b0;
        cycle_count = 0;
        
        // Initialize local bus signals
        lbus_di_a = 16'h0000;
        lbus_wrn = 1'b1;  // Not writing
        lbus_rdn = 1'b1;  // Not reading
        
        // Wait for reset to complete
        @(posedge lbus_rstn);
        #(CLK_PERIOD * 10);
        
        // Write message data
        write_message(test_message);
        
        // Write random number
        write_random(test_random);
        
        // Trigger signature generation
        trigger_signature();
        
        // Wait for signature to complete
        wait_signature_complete();
        
        // Read partial signature (lower 32 bytes)
        read_partial_signature(signature_result);
        
        // Verify signature result
        if (signature_result != 256'h0000000000000000000000000000000000000000000000000000000000000000) begin
            $display("[SUCCESS] Signature generation completed, partial signature: 0x%064h", signature_result);
        end else begin
            $display("[ERROR] Signature generation failed, result is all zeros");
        end
        
        // End test
        test_done = 1'b1;
        $finish;
    end
    
    // Count clock cycles
//    always @(posedge lbus_clkn) begin
//        if (cycle_count < 1000000) begin
//            cycle_count = cycle_count + 1;
//        end else begin
//            $display("[ERROR] Test timed out after %d cycles", cycle_count);
//            test_done = 1'b1;
//            $finish;
//        end
//    end
    
    // Task to write message data to local bus
    task write_message(input [511:0] message);
        integer i;
        begin
            $display("[INFO] Writing message data...");
            
            // Write 512 bits (32 words of 16 bits each)
            for (i = 0; i < 32; i = i + 1) begin
                // Address phase
                lbus_di_a = 16'h0100 + (i * 2); // Message starts at 0x0100, each word is 16 bits
                lbus_wrn = 1'b0; // Write operation (address phase)
                #CLK_PERIOD;
                
                // Data phase
                lbus_di_a = message[(i*16)+:16]; // Extract 16-bit chunk
                lbus_wrn = 1'b1; // Write operation (data phase)
                #CLK_PERIOD;
            end
            
            // Return to idle state
            lbus_di_a = 16'h0000;
            lbus_wrn = 1'b1;
            #(CLK_PERIOD * 5);
            
            $display("[INFO] Message data written successfully");
        end
    endtask
    
    // Task to write random number to local bus
    task write_random(input [255:0] random);
        integer i;
        begin
            $display("[INFO] Writing random number...");
            
            // Write 256 bits (16 words of 16 bits each)
            for (i = 0; i < 16; i = i + 1) begin
                // Address phase
                lbus_di_a = 16'h0150 + (i * 2); // Random starts at 0x0150, each word is 16 bits
                lbus_wrn = 1'b0; // Write operation (address phase)
                #CLK_PERIOD;
                
                // Data phase
                lbus_di_a = random[(i*16)+:16]; // Extract 16-bit chunk
                lbus_wrn = 1'b1; // Write operation (data phase)
                #CLK_PERIOD;
            end
            
            // Return to idle state
            lbus_di_a = 16'h0000;
            lbus_wrn = 1'b1;
            #(CLK_PERIOD * 5);
            
            $display("[INFO] Random number written successfully");
        end
    endtask
    
    // Task to trigger signature generation
    task trigger_signature();
        begin
            $display("[INFO] Triggering signature generation...");
            
            // Write control register to trigger signature
            lbus_di_a = 16'h0002; // Control register address
            lbus_wrn = 1'b0; // Address phase
            #CLK_PERIOD;
            
            lbus_di_a = 16'h0008; // Set bit 3 to trigger signature
            lbus_wrn = 1'b1; // Data phase
            #CLK_PERIOD;
            
            // Return to idle state
            lbus_di_a = 16'h0000;
            lbus_wrn = 1'b1;
            #(CLK_PERIOD * 5);
            
            $display("[INFO] Signature generation triggered");
        end
    endtask
    
    // Task to wait for signature completion
    task wait_signature_complete();
        begin
            $display("[INFO] Waiting for signature generation to complete...");
            
            // Wait for signature done signal (using LED[8] which is connected to sign_done)
            while (tb_CHIP_SASEBO_GIII_DILITHIUM.dut.led[8] == 1'b0) begin
                #CLK_PERIOD;
            end
            
            $display("[INFO] Signature generation completed after %d cycles", cycle_count);
        end
    endtask
    
    // Task to read partial signature (lower 32 bytes)
    task read_partial_signature(output [255:0] signature);
        integer i;
        begin
            $display("[INFO] Reading partial signature (lower 32 bytes)...");
            
            // Initialize signature to zero
            signature = 256'h0000000000000000000000000000000000000000000000000000000000000000;
            
            // Read 256 bits (16 words of 16 bits each) from partial signature
            for (i = 0; i < 16; i = i + 1) begin
                // Address phase
                lbus_di_a = 16'h0190 + (i * 2); // Partial signature starts at 0x0190
                lbus_rdn = 1'b0; // Read operation (address phase)
                #CLK_PERIOD;
                
                // Read data phase
                lbus_rdn = 1'b1;
                #CLK_PERIOD;
                
                // Capture data
                signature[(i*16)+:16] = lbus_do;
            end
            
            // Return to idle state
            lbus_di_a = 16'h0000;
            lbus_rdn = 1'b1;
            #(CLK_PERIOD * 5);
            
            $display("[INFO] Partial signature read: 0x%064h", signature);
        end
    endtask

endmodule