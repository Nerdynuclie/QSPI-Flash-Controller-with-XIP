// CPOL must remain static while the divider is active. The QSPI top
// ties CPOL and CPHA low. The generated clock then comes directly from phase.
module clk_div (
    input wire PCLK, PRESETn,
    input wire [22:0] DIVIDER,
    input wire EN, SPI_BUSY, CPOL, CPHA,
    output wire SCLK,
    output reg SPOS, SNEG,
    output wire sample_edge, shift_edge
);
    reg [22:0] count;
    reg phase;
    assign SCLK = phase ^ CPOL;

    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            phase <= 1'b0;
            count <= 0;
            SPOS  <= 1'b0;
            SNEG  <= 1'b0;
        end else begin
            SPOS <= 1'b0;
            SNEG <= 1'b0;
            if (!SPI_BUSY || !EN) begin
                phase <= 1'b0;
                count <= 0;
            end else if (count >= DIVIDER - 1'b1) begin
                SPOS  <= !SCLK;
                SNEG  <= SCLK;
                phase <= !phase;
                count <= 0;
            end else count <= count + 1'b1;
        end
    end

    assign sample_edge = (CPHA ^ CPOL) ? SNEG : SPOS;
    assign shift_edge  = (CPHA ^ CPOL) ? SPOS : SNEG;
endmodule
