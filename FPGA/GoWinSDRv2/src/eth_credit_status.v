// Bare UDP payload: "CRED", version 1, free MTU slots, received UDP count.
// Sequence counts ALL received UDP frames, including rejected frames, not
// DDR commits or RF delivery. End-to-end ACK/CRC handles payload loss.
// Credit is supplied in eth_rx_clk and includes ingress FIFO headroom.
module eth_credit_status #(
    parameter integer REFRESH_CYCLES = 125000 // 1 ms at 125 MHz
)(
    input wire eth_rx_clk, eth_rx_rst_n, rx_frame_end,
    input wire [15:0] credit_value,
    input wire eth_tx_clk, eth_tx_rst_n, tx_grant,
    output wire tx_request,
    output reg [7:0] tx_data,
    output reg tx_data_valid, tx_frame_start
);
    reg [15:0] rx_sequence;
    reg [31:0] mailbox;
    reg request_toggle, ack_toggle;
    reg ack_meta, ack_sync;
    localparam integer REFRESH_BITS = (REFRESH_CYCLES < 2) ? 1 : $clog2(REFRESH_CYCLES+1);
    reg [REFRESH_BITS-1:0] refresh_count;
    reg [31:0] source_snapshot;
    reg snapshot_changed;
    reg first_report;

    // Bundled-data CDC: hold the complete snapshot until acknowledged.
    // Report FIFO drainage too: a host with zero credit sends no new frame.
    always @(posedge eth_rx_clk or negedge eth_rx_rst_n) begin
        if (!eth_rx_rst_n) begin
            rx_sequence<=0; mailbox<=0; request_toggle<=0;
            ack_meta<=0; ack_sync<=0; refresh_count<=0; first_report<=1;
            source_snapshot<=0; snapshot_changed<=0;
        end else begin
            ack_meta<=ack_toggle;
            ack_sync<=ack_meta;
            // Pipeline status comparison away from the admission/valid path.
            source_snapshot<={credit_value,rx_sequence};
            snapshot_changed<=(mailbox!=source_snapshot);
            if (rx_frame_end) rx_sequence<=rx_sequence+1'b1;
            if (refresh_count < REFRESH_CYCLES) refresh_count<=refresh_count+1'b1;
            if (request_toggle==ack_sync && !rx_frame_end &&
                (first_report || snapshot_changed ||
                 refresh_count>=REFRESH_CYCLES)) begin
                mailbox<=source_snapshot;
                request_toggle<=~request_toggle;
                refresh_count<=0;
                first_report<=0;
            end
        end
    end

    reg req_meta, req_sync;
    reg [31:0] pending_snapshot, active_snapshot;
    reg pending;
    reg [1:0] state;
    reg [3:0] byte_index;
    localparam ST_IDLE=0, ST_START=1, ST_SEND=2, ST_DONE=3;
    wire update_pending = (req_sync != ack_toggle);
    assign tx_request = pending && state==ST_IDLE;

    always @(posedge eth_tx_clk or negedge eth_tx_rst_n) begin
        if (!eth_tx_rst_n) begin
            req_meta<=0; req_sync<=0; ack_toggle<=0;
            pending_snapshot<=0; active_snapshot<=0; pending<=0;
            state<=ST_IDLE; byte_index<=0;
            tx_data<=0; tx_data_valid<=0; tx_frame_start<=0;
        end else begin
            req_meta<=request_toggle;
            req_sync<=req_meta;
            tx_data_valid<=0;
            tx_frame_start<=0;
            if (update_pending) begin
                pending_snapshot<=mailbox;
                pending<=1;
                ack_toggle<=req_sync;
            end
            case (state)
                ST_IDLE: if (tx_grant && pending) begin
                    // Freeze this packet while newer reports are coalesced.
                    active_snapshot<=pending_snapshot;
                    if (!update_pending) pending<=0;
                    state<=ST_START;
                end
                ST_START: begin
                    tx_frame_start<=1;
                    byte_index<=0;
                    state<=ST_SEND;
                end
                ST_SEND: begin
                    tx_data_valid<=1;
                    case(byte_index)
                        0: tx_data<=8'h43;
                        1: tx_data<=8'h52;
                        2: tx_data<=8'h45;
                        3: tx_data<=8'h44;
                        4: tx_data<=8'h01;
                        5: tx_data<=active_snapshot[31:24];
                        6: tx_data<=active_snapshot[23:16];
                        7: tx_data<=active_snapshot[15:8];
                        8: tx_data<=active_snapshot[7:0];
                    endcase
                    if(byte_index==8) state<=ST_DONE;
                    else byte_index<=byte_index+1'b1;
                end
                ST_DONE: state<=ST_IDLE;
                default: state<=ST_IDLE;
            endcase
        end
    end
endmodule
