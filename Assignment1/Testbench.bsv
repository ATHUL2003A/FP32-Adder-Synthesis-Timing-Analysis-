package Tb;

import FloatingPointAdder :: *;
import StmtFSM :: *;

module mkTb (Empty);
   // Instantiate the floating-point adder for 32 bits.8 bits exponent and 23 bits mantissa
   Ifc_floating_point_adder#(8, 23) dut <- mkFloatingPointAdder;

   // Helper function: Convert a 32-bit hex to the FP struct
   function FP#(8, 23) toFP(Bit#(32) v);
      return FP { sign: unpack(v[31]), expo: v[30:23], mant: v[22:0] };
   endfunction
   
   // Helper function: Convert the FP struct back to a 32-bit hex
   function Bit#(32) fromFP(FP#(8, 23) v);
      return {pack(v.sign), v.expo, v.mant};
   endfunction

   Reg#(int) pass_count <- mkReg(0);
   Reg#(int) fail_count <- mkReg(0);
   
   // A sequence block helper that runs a single test case
   function Stmt do_test(Bit#(32) a, Bit#(32) b, Bit#(32) exp_res, Bool e_inv, Bool e_ovf, Bool e_udf, Bool e_inx);
      return seq
         // Feed the inputs
         dut.ma_put_operands(toFP(a), toFP(b));
         
         // Retrieve and check the outputs
         action
            let res <- dut.mav_get_result();
            let actual_res = fromFP(res.value);
            let flags = res.flags;
            
            Bool passed = (actual_res == exp_res) && 
                          (flags.invalid == e_inv) && 
                          (flags.overflow == e_ovf) && 
                          (flags.underflow == e_udf) && 
                          (flags.inexact == e_inx);

            if (passed) begin
               $display("PASS: %x + %x = %x", a, b, actual_res);
               pass_count <= pass_count + 1;
            end else begin
               $display("FAIL: %x + %x", a, b);
               $display("  Expected: %x (Flags: I=%b O=%b U=%b X=%b)", exp_res, e_inv, e_ovf, e_udf, e_inx);
               $display("  Got:      %x (Flags: I=%b O=%b U=%b X=%b)", actual_res, flags.invalid, flags.overflow, flags.underflow, flags.inexact);
               fail_count <= fail_count + 1;
            end
         endaction
      endseq;
   endfunction

   // The main state machine running all the public test cases
   Stmt main_test = seq
      $display("Starting IEEE-754 Floating Point Adder Tests...");
      $display("--------------------------------------------------");

      // Case 1: Positive zeros
      do_test(32'h00000000, 32'h00000000, 32'h00000000, False, False, False, False);
      // Case 2: Negative zeros
      do_test(32'h80000000, 32'h80000000, 32'h80000000, False, False, False, False);
      // Case 3: Mixed-sign zeros
      do_test(32'h00000000, 32'h80000000, 32'h00000000, False, False, False, False);
      // Case 4: Zero identity (+0 + -1.5)
      do_test(32'h00000000, 32'hBFC00000, 32'hBFC00000, False, False, False, False);
      // Case 5: Ordinary exact (1.5 + 2.25)
      do_test(32'h3FC00000, 32'h40100000, 32'h40700000, False, False, False, False);
      // Case 6: Exact cancellation (1 + -1)
      do_test(32'h3F800000, 32'hBF800000, 32'h00000000, False, False, False, False);
      // Case 7: Exact subnormal addition
      do_test(32'h00000001, 32'h00000001, 32'h00000002, False, False, False, False);
      // Case 8: Exact subnormal-to-normal boundary
      do_test(32'h007FFFFF, 32'h00000001, 32'h00800000, False, False, False, False);
      // Case 9: Halfway tie rounds to even
      do_test(32'h3F800000, 32'h33800000, 32'h3F800000, False, False, False, True);
      // Case 10: Overflow
      do_test(32'h7F7FFFFF, 32'h7F7FFFFF, 32'h7F800000, False, True, False, True);
      // Case 11: Quiet NaN
      do_test(32'h7FC12345, 32'h3F800000, 32'h7FC00000, False, False, False, False);
      // Case 12: Signalling NaN
      do_test(32'h7F800001, 32'h3F800000, 32'h7FC00000, True, False, False, False);
      // Case 13: Opposite infinities
      do_test(32'h7F800000, 32'hFF800000, 32'h7FC00000, True, False, False, False);
      // Case 14: One infinity
      do_test(32'hFF800000, 32'h3F800000, 32'hFF800000, False, False, False, False);

      // Finish and report summary
      action
         $display("--------------------------------------------------");
         $display("Tests Completed.");
         $display("Passed: %0d", pass_count);
         $display("Failed: %0d", fail_count);
         if (fail_count == 0) $display("SUCCESS: ALL TEST CASES PASSED!");
         $finish;
      endaction
   endseq;

   mkAutoFSM(main_test);
endmodule

endpackage
