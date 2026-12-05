
module adder(
    input A, 
    input B, 
    input cIn, 
    output cOut,
    output result
);

    //Step One: Ask yourself "Is this design need to be sequential or combinational?"
    
    //ANSWER: Combinational, this one bit adder uses a logic tree to decide the value of cOut and result 
    
    
    //Logic Tree (You can make this on your own using K-Maps!)
    assign result = A ^ B ^ cIn; //This is the same as the logic equation you reached from your k-map
    
    assign cOut = (A & B) | (B & cIn) | (A & cIn);


endmodule 
