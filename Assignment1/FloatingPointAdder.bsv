// Assignment 1: Floating Point Adder
package FloatingPointAdder;

import FIFOF :: *;

typedef struct {
   Bool     sign;
   Bit#(e)  expo;
   Bit#(m)  mant;
} FP#(numeric type e, numeric type m)
deriving (Bits, Eq, FShow);

typedef struct {
   Bool invalid;
   Bool overflow;
   Bool underflow;
   Bool inexact;
} FPException deriving (Bits, Eq, FShow);

typedef struct {
   FP#(e,m)     value;
   FPException  flags;
} FPResult#(numeric type e, numeric type m)
deriving (Bits, Eq, FShow);

interface Ifc_floating_point_adder#(numeric type e, numeric type m);
   method Action ma_put_operands (FP#(e,m) op1, FP#(e,m) op2);
   method ActionValue#(FPResult#(e,m)) mav_get_result ();
endinterface

module mkFloatingPointAdder (Ifc_floating_point_adder#(e, m))
   provisos (
      Add#(2, _e0, e),
      Add#(2, _m0, m),
      Add#(a__, e, 32)
   );

   FIFOF#(Tuple2#(FP#(e,m), FP#(e,m))) ff_input  <- mkFIFOF;
   FIFOF#(FPResult#(e,m))              ff_output <- mkFIFOF;

   function Bit#(8) get_lz(Bit#(n) val);
      Bit#(8) lz = fromInteger(valueOf(n));
      for (Integer i = 0; i < valueOf(n); i = i + 1) begin
         if (val[i] == 1) lz = fromInteger(valueOf(n) - 1 - i);
      end
      return lz;
   endfunction

   
   // extraction and computation

   rule rl_compute;
      let operands = ff_input.first;
      
      FP#(e,m) op1 = tpl_1(operands);
      FP#(e,m) op2 = tpl_2(operands);
      //extracting mantissa,exponent and signs

      Bit#(e) expA = op1.expo; Bit#(m) fracA = op1.mant; Bool signA = op1.sign;
      Bit#(e) expB = op2.expo; Bit#(m) fracB = op2.mant; Bool signB = op2.sign;
      
      // 1. Decode Special and Edge Cases
      Bool is_zeroA = (expA == 0) && (fracA == 0);
      Bool is_zeroB = (expB == 0) && (fracB == 0);
      
      Bool is_subnormA = (expA == 0) && (fracA != 0);
      Bool is_subnormB = (expB == 0) && (fracB != 0);
      
      Bool is_infA = (expA == '1) && (fracA == 0);
      Bool is_infB = (expB == '1) && (fracB == 0);
      
      Bool is_nanA = (expA == '1) && (fracA != 0);
      Bool is_nanB = (expB == '1) && (fracB != 0);
      
      Bool is_snanA = is_nanA && (fracA[valueOf(m)-1] == 0);
      Bool is_snanB = is_nanB && (fracB[valueOf(m)-1] == 0);
      
      Bool is_qnanA = is_nanA && (fracA[valueOf(m)-1] == 1);
      Bool is_qnanB = is_nanB && (fracB[valueOf(m)-1] == 1);
      
      // 2. Extract Hidden Bits (0 for subnormals/zeros, 1 for normals)
      Bit#(TAdd#(m, 1)) mantA_ext = is_subnormA || is_zeroA ? {1'b0, fracA} : {1'b1, fracA};
      Bit#(TAdd#(m, 1)) mantB_ext = is_subnormB || is_zeroB ? {1'b0, fracB} : {1'b1, fracB};
      
      // Zero-extend exponents to 32 bits to prevent arithmetic overflow
      Int#(32) eff_expA = (expA == 0) ? 1 : unpack(zeroExtend(expA));
      Int#(32) eff_expB = (expB == 0) ? 1 : unpack(zeroExtend(expB));
      
      // 3. Sort by Magnitude
      Bool a_larger = (eff_expA > eff_expB) || ((eff_expA == eff_expB) && (mantA_ext >= mantB_ext));
      
      Int#(32) exp_large = a_larger ? eff_expA : eff_expB;
      Int#(32) exp_small = a_larger ? eff_expB : eff_expA;
      
      Bit#(TAdd#(m, 1)) mant_large = a_larger ? mantA_ext : mantB_ext;
      Bit#(TAdd#(m, 1)) mant_small = a_larger ? mantB_ext : mantA_ext;
      
      Bool sign_large = a_larger ? signA : signB;
      Bool sign_small = a_larger ? signB : signA;
      
      // 4. Align Mantissas (Shift Smaller)
      Int#(32) exp_diff = exp_large - exp_small;
      
      Bit#(TAdd#(m, 4)) ext_large = {mant_large, 3'b000};
      Bit#(TAdd#(m, 4)) ext_small = {mant_small, 3'b000};
      
      Bit#(8) shift_bits = truncate(pack(exp_diff));
      UInt#(8) shift_val = unpack(shift_bits);
      
      Bit#(TAdd#(m, 4)) shifted_small = ext_small >> shift_val;
      
      // OPTIMIZED STICKY BIT CALCULATION
      Bit#(TAdd#(m, 4)) sticky_mask = (1 << shift_val) - 1;
      Bit#(1) sticky = ((ext_small & sticky_mask) != 0) ? 1 : 0;
      
      if (exp_diff > fromInteger(valueOf(m) + 3)) begin
         shifted_small = 0;
         sticky = (mant_small != 0) ? 1 : 0;
      end
      
      // 5. Addition or Subtraction Datapath
      Bool eff_sub = (sign_large != sign_small);
      
      Bit#(TAdd#(m, 5)) ext_large_s = {ext_large, 1'b0};
      Bit#(TAdd#(m, 5)) ext_small_s = {shifted_small, sticky};
      
      Bit#(TAdd#(m, 6)) op_l = {1'b0, ext_large_s};
      Bit#(TAdd#(m, 6)) op_r = {1'b0, ext_small_s};
      Bit#(TAdd#(m, 6)) sum = 0;
      
      if (eff_sub) sum = op_l - op_r;
      else         sum = op_l + op_r;
      
      // 6. Normalization
      Bit#(8) lz = get_lz(sum); // Replaced slow loop with fast function
      
      Int#(32) lz_32 = unpack(zeroExtend(lz));
      Int#(32) unrestricted_exp = exp_large + 1 - lz_32;
      
      Int#(32) norm_exp = 1;
      Bit#(TAdd#(m, 6)) norm_sum = sum;
      
      if (sum != 0) begin
         if (unrestricted_exp < 1) begin
            Bit#(8) shift_bits_norm = truncate(pack(exp_large));
            UInt#(8) shift_uint = unpack(shift_bits_norm);
            norm_sum = sum << shift_uint;
            norm_exp = 1;
         end else begin
            Bit#(8) shift_bits_norm = truncate(pack(lz_32));
            UInt#(8) shift_uint = unpack(shift_bits_norm);
            norm_sum = sum << shift_uint;
            norm_exp = unrestricted_exp;
         end
      end
      
      // 7. Round to Nearest, Ties to Even
      Bit#(1) half_bit = norm_sum[4];
      Bit#(1) rest_bits = (norm_sum[3:0] != 0) ? 1 : 0;
      Bit#(1) lsb_bit  = norm_sum[5];
      
      Bool round_up = (half_bit == 1) && (rest_bits == 1 || lsb_bit == 1);
      Bool inexact_pre = (half_bit == 1) || (rest_bits == 1);
      
      Bit#(TAdd#(m, 1)) mant_with_hidden = norm_sum[valueOf(m)+5 : 5];
      Bit#(TAdd#(m, 2)) mant_rounded = {1'b0, mant_with_hidden} + (round_up ? 1 : 0);
      
      Bit#(m) final_mant = mant_rounded[valueOf(m)-1 : 0];
      Int#(32) final_exp = norm_exp;
      
      if (mant_rounded[valueOf(m)+1] == 1) begin
         final_exp = final_exp + 1;
         final_mant = 0;
      end
      
      // 8. Generate Result & Flags Datapath
      Bool is_tiny = (final_exp <= 1) && (mant_rounded[valueOf(m)] == 0);
      Bool overflow_flag = False;
      Bool underflow_flag = False;
      Bool inexact_flag = inexact_pre;
      
      Bit#(e) out_exp = 0;
      Bit#(m) out_mant = final_mant;
      Bool out_sign = sign_large;
      
      Bit#(e) max_exp_bits = '1; 
      Int#(32) max_exp_val = unpack(zeroExtend(max_exp_bits));
      
      if (sum == 0 && eff_sub) begin
         out_sign = False;
         out_exp = 0;
         out_mant = 0;
         inexact_flag = False;
      end else if (final_exp >= max_exp_val) begin
         overflow_flag = True;
         inexact_flag = True;
         out_exp = '1;
         out_mant = 0;
      end else if (is_tiny) begin
         out_exp = 0;
         if (inexact_flag) underflow_flag = True;
      end else begin
         out_exp = truncate(pack(final_exp));
      end
      
      // 9. Exception Precedence and Output Bypass
      Bool any_snan = is_snanA || is_snanB;
      Bool any_qnan = is_qnanA || is_qnanB;
      
      FPException final_flags = FPException {invalid: False, overflow: False, underflow: False, inexact: False};
      FP#(e,m) final_val = FP {sign: out_sign, expo: out_exp, mant: out_mant};
      
      Bit#(m) canon_nan_mant = 0;
      canon_nan_mant[valueOf(m)-1] = 1;
      FP#(e,m) canon_nan = FP {sign: False, expo: '1, mant: canon_nan_mant};
      
      if (any_snan) begin
         final_val = canon_nan;
         final_flags.invalid = True;
      end else if (any_qnan) begin
         final_val = canon_nan;
      end else if (is_infA && is_infB && (signA != signB)) begin
         final_val = canon_nan;
         final_flags.invalid = True;
      end else if (is_infA || is_infB) begin
         if (is_infA) final_val = op1;
         else final_val = op2;
      end else if (is_zeroA && is_zeroB) begin
         final_val.expo = 0;
         final_val.mant = 0;
         if (signA == signB) final_val.sign = signA;
         else final_val.sign = False; 
      end else if (is_zeroA) begin
         final_val = op2;
      end else if (is_zeroB) begin
         final_val = op1;
      end else begin
         final_flags.overflow = overflow_flag;
         final_flags.underflow = underflow_flag;
         final_flags.inexact = inexact_flag;
      end
      
      ff_output.enq(FPResult {value: final_val, flags: final_flags});
      ff_input.deq; // Clear the input operands after processing
   endrule

   method Action ma_put_operands (FP#(e,m) op1, FP#(e,m) op2);
      ff_input.enq(tuple2(op1, op2));
   endmethod

   method ActionValue#(FPResult#(e,m)) mav_get_result ();
      ff_output.deq;
      return ff_output.first;
   endmethod

endmodule : mkFloatingPointAdder

endpackage : FloatingPointAdder
