// Mode 0 frame sequencer. The descriptor is held stable by the dispatcher.
// Every active state accounts for one or more rising edges at the flash.
module qspi_fsm (
    input wire SCLK, RESETn, START,
    input wire [1:0] addr_SPI_MODE, mode_SPI_MODE, data_SPI_MODE,
    input wire [15:0] data_len,
    input wire READ_EN, WRITE_EN, ERASE_EN,
    input wire [7:0] DUMMY_CYCLE,
    input wire OPCODE_EN, ADDR_EN, DATA_EN, DUMMY_EN, MODE_EN,
    input wire tx_done, rx_done, WIP,
    output wire load_wren, load_opcode, load_addr, load_data, load_status, load_mode,
    output wire Tx_Shift, Rx_Load, Rx_Shift, status_rx,
    output reg [1:0] SPI_MODE,
    output reg [3:0] Ioen,
    output reg CS_n,
    output wire Busy, Done
);
    localparam [3:0] IDLE=0, SHIFT_OPCODE=1, SHIFT_ADDR=2, SHIFT_MODE=3,
                     DUMMY_STATE=4, SHIFT_DATA=5, READ_DATA=6, GAP_OP=7,
                     STATUS_READ=8, DONE_STATE=9, SHIFT_WREN=10,
                     SHIFT_STATUS=11, GAP_STATUS=12;

    reg [3:0] current_state, next_state;
    reg [7:0] dummy_count;
    reg [1:0] gap_count;
    wire program_or_erase = WRITE_EN || ERASE_EN;
    wire use_data = DATA_EN && (data_len != 0);
    wire use_dummy = DUMMY_EN && (DUMMY_CYCLE != 0);
    wire [3:0] end_op = program_or_erase ? GAP_STATUS : DONE_STATE;
    // Each disabled phase falls through to the next enabled phase.
    wire [3:0] data_phase = (READ_EN && use_data) ? READ_DATA :
                            (WRITE_EN && use_data) ? SHIFT_DATA : end_op;
    wire [3:0] after_mode = use_dummy ? DUMMY_STATE : data_phase;
    wire [3:0] after_addr = MODE_EN ? SHIFT_MODE : after_mode;
    wire [3:0] after_opcode = ADDR_EN ? SHIFT_ADDR : after_addr;

    always @* begin
        next_state = current_state;
        case (current_state)
            IDLE: if (START && OPCODE_EN)
                      next_state = program_or_erase ? SHIFT_WREN : SHIFT_OPCODE;
            SHIFT_WREN:   if (tx_done) next_state = GAP_OP;
            GAP_OP:       if (&gap_count) next_state = SHIFT_OPCODE;
            SHIFT_OPCODE: if (tx_done) next_state = after_opcode;
            SHIFT_ADDR:   if (tx_done) next_state = after_addr;
            SHIFT_MODE:   if (tx_done) next_state = after_mode;
            DUMMY_STATE:  if (dummy_count == 8'd1) next_state = data_phase;
            SHIFT_DATA:   if (tx_done) next_state = end_op;
            READ_DATA:    if (rx_done) next_state = DONE_STATE;
            GAP_STATUS:   if (&gap_count) next_state = SHIFT_STATUS;
            SHIFT_STATUS: if (tx_done) next_state = STATUS_READ;
            STATUS_READ:  if (rx_done) begin
                if (!WIP) next_state = DONE_STATE;
                else      next_state = GAP_STATUS;
            end
            DONE_STATE: next_state = IDLE;
            default:    next_state = IDLE;
        endcase
    end

    // Four deselected clocks between commands. The flash samples on rises.
    always @(negedge SCLK or negedge RESETn) begin
        if (!RESETn) begin
            current_state <= IDLE;
            CS_n          <= 1'b1;
            gap_count     <= 0;
            dummy_count   <= 0;
        end else begin
            current_state <= next_state;
            CS_n <= (next_state == IDLE || next_state == DONE_STATE ||
                     next_state == GAP_OP || next_state == GAP_STATUS);
            if (current_state == GAP_OP || current_state == GAP_STATUS)
                gap_count <= gap_count + 1'b1;
            else gap_count <= 0;
            if (current_state == DUMMY_STATE)
                dummy_count <= dummy_count - 1'b1;
            else if (next_state == DUMMY_STATE)
                dummy_count <= DUMMY_CYCLE;
            else dummy_count <= 0;
        end
    end

    wire changing = (next_state != current_state);
    assign load_wren   = changing && (next_state == SHIFT_WREN);
    assign load_opcode = changing && (next_state == SHIFT_OPCODE);
    assign load_addr   = changing && (next_state == SHIFT_ADDR);
    assign load_mode   = changing && (next_state == SHIFT_MODE);
    assign load_data   = changing && (next_state == SHIFT_DATA);
    assign load_status = changing && (next_state == SHIFT_STATUS);
    assign status_rx   = (current_state == SHIFT_STATUS || current_state == STATUS_READ);
    assign Rx_Load     = changing && (next_state == READ_DATA || next_state == STATUS_READ);
    assign Rx_Shift    = (current_state == READ_DATA || current_state == STATUS_READ);
    assign Tx_Shift    = (current_state == SHIFT_WREN || current_state == SHIFT_OPCODE ||
                          current_state == SHIFT_ADDR || current_state == SHIFT_MODE ||
                          current_state == SHIFT_DATA || current_state == SHIFT_STATUS);
    assign Done = (current_state == DONE_STATE);
    assign Busy = (current_state != IDLE && !Done);

    always @* begin
        case (current_state)
            SHIFT_ADDR: SPI_MODE = addr_SPI_MODE;
            SHIFT_MODE: SPI_MODE = mode_SPI_MODE;
            SHIFT_DATA, READ_DATA: SPI_MODE = data_SPI_MODE;
            default: SPI_MODE = 2'b00;
        endcase
    end
    // Release every pin during receive, dummy cycles, gaps and idle.
    always @* begin
        Ioen = 4'b0000;
        if (Tx_Shift) begin
            case (SPI_MODE)
                2'b10: Ioen = 4'b1111;
                2'b01: Ioen = 4'b0011;
                default: Ioen = 4'b0001;
            endcase
        end
    end
endmodule
