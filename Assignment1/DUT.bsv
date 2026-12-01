package DUT;

import FloatingPointAdder :: *;

(* synthesize *)
module mkDUT (Ifc_floating_point_adder#(8, 23));
   Ifc_floating_point_adder#(8, 23) adder <- mkFloatingPointAdder;
   return adder;
endmodule

endpackage
