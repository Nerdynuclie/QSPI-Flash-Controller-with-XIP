module write_ptr #(parameter DEPTH=8) (
    input  wire wr_clk, wr_rst, wr_en,
    input  wire [$clog2(DEPTH):0] req_to_rdptr,
    output reg  [$clog2(DEPTH):0] wr_ptr,
    output wire [$clog2(DEPTH)-1:0] wr_addr,
    output reg                    fifo_full
);
    localparam AW = $clog2(DEPTH);
    // req_to_rdptr is already synchronized and converted to binary.
    wire push = wr_en && !fifo_full;
    wire [AW:0] wr_ptr_next = wr_ptr + {{AW{1'b0}}, push};
    wire [AW:0] full_target = {~req_to_rdptr[AW],req_to_rdptr[AW-1:0]};
    assign wr_addr = wr_ptr[AW-1:0];

    always @(posedge wr_clk or negedge wr_rst) begin
        if (!wr_rst) begin
            wr_ptr    <= 0;
            fifo_full <= 1'b0;
        end else begin
            wr_ptr    <= wr_ptr_next;
            // Recheck even with no write. A reader may have freed space.
            fifo_full <= (wr_ptr_next == full_target);
        end
    end
endmodule
