// QPSK Costas: z_out = z_in * exp(-j*phase).
// 32-bit turn accumulator; explicit Q1.11 LUT and registered signed mixer.
module costas #(
    parameter integer KP_SHIFT = 13,
    parameter integer KI_SHIFT = 3,
    parameter signed [31:0] MAX_FREQ_WORD = 32'sd16777216
)(
    input rst_n,
    input sample_clk,
    input sample_valid,
    input signed [11:0] sample_i1,
    input signed [11:0] sample_q1,
    output reg signed [11:0] data_out_i,
    output reg signed [11:0] data_out_q,
    output reg data_valid,
    output wire [31:0] phase_dbg,
    output wire signed [31:0] frequency_dbg,
    output wire signed [13:0] error_dbg
);
    function signed [11:0] quarter_sine;
        input [8:0] index;
        begin
            case(index)
                9'd0: quarter_sine = 12'sd0;
                9'd1: quarter_sine = 12'sd13;
                9'd2: quarter_sine = 12'sd25;
                9'd3: quarter_sine = 12'sd38;
                9'd4: quarter_sine = 12'sd50;
                9'd5: quarter_sine = 12'sd63;
                9'd6: quarter_sine = 12'sd75;
                9'd7: quarter_sine = 12'sd88;
                9'd8: quarter_sine = 12'sd100;
                9'd9: quarter_sine = 12'sd113;
                9'd10: quarter_sine = 12'sd126;
                9'd11: quarter_sine = 12'sd138;
                9'd12: quarter_sine = 12'sd151;
                9'd13: quarter_sine = 12'sd163;
                9'd14: quarter_sine = 12'sd176;
                9'd15: quarter_sine = 12'sd188;
                9'd16: quarter_sine = 12'sd201;
                9'd17: quarter_sine = 12'sd213;
                9'd18: quarter_sine = 12'sd226;
                9'd19: quarter_sine = 12'sd238;
                9'd20: quarter_sine = 12'sd251;
                9'd21: quarter_sine = 12'sd263;
                9'd22: quarter_sine = 12'sd275;
                9'd23: quarter_sine = 12'sd288;
                9'd24: quarter_sine = 12'sd300;
                9'd25: quarter_sine = 12'sd313;
                9'd26: quarter_sine = 12'sd325;
                9'd27: quarter_sine = 12'sd338;
                9'd28: quarter_sine = 12'sd350;
                9'd29: quarter_sine = 12'sd362;
                9'd30: quarter_sine = 12'sd375;
                9'd31: quarter_sine = 12'sd387;
                9'd32: quarter_sine = 12'sd399;
                9'd33: quarter_sine = 12'sd412;
                9'd34: quarter_sine = 12'sd424;
                9'd35: quarter_sine = 12'sd436;
                9'd36: quarter_sine = 12'sd449;
                9'd37: quarter_sine = 12'sd461;
                9'd38: quarter_sine = 12'sd473;
                9'd39: quarter_sine = 12'sd485;
                9'd40: quarter_sine = 12'sd497;
                9'd41: quarter_sine = 12'sd510;
                9'd42: quarter_sine = 12'sd522;
                9'd43: quarter_sine = 12'sd534;
                9'd44: quarter_sine = 12'sd546;
                9'd45: quarter_sine = 12'sd558;
                9'd46: quarter_sine = 12'sd570;
                9'd47: quarter_sine = 12'sd582;
                9'd48: quarter_sine = 12'sd594;
                9'd49: quarter_sine = 12'sd606;
                9'd50: quarter_sine = 12'sd618;
                9'd51: quarter_sine = 12'sd630;
                9'd52: quarter_sine = 12'sd642;
                9'd53: quarter_sine = 12'sd654;
                9'd54: quarter_sine = 12'sd666;
                9'd55: quarter_sine = 12'sd678;
                9'd56: quarter_sine = 12'sd690;
                9'd57: quarter_sine = 12'sd701;
                9'd58: quarter_sine = 12'sd713;
                9'd59: quarter_sine = 12'sd725;
                9'd60: quarter_sine = 12'sd737;
                9'd61: quarter_sine = 12'sd748;
                9'd62: quarter_sine = 12'sd760;
                9'd63: quarter_sine = 12'sd772;
                9'd64: quarter_sine = 12'sd783;
                9'd65: quarter_sine = 12'sd795;
                9'd66: quarter_sine = 12'sd807;
                9'd67: quarter_sine = 12'sd818;
                9'd68: quarter_sine = 12'sd830;
                9'd69: quarter_sine = 12'sd841;
                9'd70: quarter_sine = 12'sd852;
                9'd71: quarter_sine = 12'sd864;
                9'd72: quarter_sine = 12'sd875;
                9'd73: quarter_sine = 12'sd887;
                9'd74: quarter_sine = 12'sd898;
                9'd75: quarter_sine = 12'sd909;
                9'd76: quarter_sine = 12'sd920;
                9'd77: quarter_sine = 12'sd932;
                9'd78: quarter_sine = 12'sd943;
                9'd79: quarter_sine = 12'sd954;
                9'd80: quarter_sine = 12'sd965;
                9'd81: quarter_sine = 12'sd976;
                9'd82: quarter_sine = 12'sd987;
                9'd83: quarter_sine = 12'sd998;
                9'd84: quarter_sine = 12'sd1009;
                9'd85: quarter_sine = 12'sd1020;
                9'd86: quarter_sine = 12'sd1031;
                9'd87: quarter_sine = 12'sd1042;
                9'd88: quarter_sine = 12'sd1052;
                9'd89: quarter_sine = 12'sd1063;
                9'd90: quarter_sine = 12'sd1074;
                9'd91: quarter_sine = 12'sd1085;
                9'd92: quarter_sine = 12'sd1095;
                9'd93: quarter_sine = 12'sd1106;
                9'd94: quarter_sine = 12'sd1116;
                9'd95: quarter_sine = 12'sd1127;
                9'd96: quarter_sine = 12'sd1137;
                9'd97: quarter_sine = 12'sd1148;
                9'd98: quarter_sine = 12'sd1158;
                9'd99: quarter_sine = 12'sd1168;
                9'd100: quarter_sine = 12'sd1179;
                9'd101: quarter_sine = 12'sd1189;
                9'd102: quarter_sine = 12'sd1199;
                9'd103: quarter_sine = 12'sd1209;
                9'd104: quarter_sine = 12'sd1219;
                9'd105: quarter_sine = 12'sd1229;
                9'd106: quarter_sine = 12'sd1239;
                9'd107: quarter_sine = 12'sd1249;
                9'd108: quarter_sine = 12'sd1259;
                9'd109: quarter_sine = 12'sd1269;
                9'd110: quarter_sine = 12'sd1279;
                9'd111: quarter_sine = 12'sd1289;
                9'd112: quarter_sine = 12'sd1299;
                9'd113: quarter_sine = 12'sd1308;
                9'd114: quarter_sine = 12'sd1318;
                9'd115: quarter_sine = 12'sd1328;
                9'd116: quarter_sine = 12'sd1337;
                9'd117: quarter_sine = 12'sd1347;
                9'd118: quarter_sine = 12'sd1356;
                9'd119: quarter_sine = 12'sd1365;
                9'd120: quarter_sine = 12'sd1375;
                9'd121: quarter_sine = 12'sd1384;
                9'd122: quarter_sine = 12'sd1393;
                9'd123: quarter_sine = 12'sd1402;
                9'd124: quarter_sine = 12'sd1411;
                9'd125: quarter_sine = 12'sd1421;
                9'd126: quarter_sine = 12'sd1430;
                9'd127: quarter_sine = 12'sd1439;
                9'd128: quarter_sine = 12'sd1447;
                9'd129: quarter_sine = 12'sd1456;
                9'd130: quarter_sine = 12'sd1465;
                9'd131: quarter_sine = 12'sd1474;
                9'd132: quarter_sine = 12'sd1483;
                9'd133: quarter_sine = 12'sd1491;
                9'd134: quarter_sine = 12'sd1500;
                9'd135: quarter_sine = 12'sd1508;
                9'd136: quarter_sine = 12'sd1517;
                9'd137: quarter_sine = 12'sd1525;
                9'd138: quarter_sine = 12'sd1533;
                9'd139: quarter_sine = 12'sd1542;
                9'd140: quarter_sine = 12'sd1550;
                9'd141: quarter_sine = 12'sd1558;
                9'd142: quarter_sine = 12'sd1566;
                9'd143: quarter_sine = 12'sd1574;
                9'd144: quarter_sine = 12'sd1582;
                9'd145: quarter_sine = 12'sd1590;
                9'd146: quarter_sine = 12'sd1598;
                9'd147: quarter_sine = 12'sd1606;
                9'd148: quarter_sine = 12'sd1614;
                9'd149: quarter_sine = 12'sd1621;
                9'd150: quarter_sine = 12'sd1629;
                9'd151: quarter_sine = 12'sd1637;
                9'd152: quarter_sine = 12'sd1644;
                9'd153: quarter_sine = 12'sd1652;
                9'd154: quarter_sine = 12'sd1659;
                9'd155: quarter_sine = 12'sd1666;
                9'd156: quarter_sine = 12'sd1674;
                9'd157: quarter_sine = 12'sd1681;
                9'd158: quarter_sine = 12'sd1688;
                9'd159: quarter_sine = 12'sd1695;
                9'd160: quarter_sine = 12'sd1702;
                9'd161: quarter_sine = 12'sd1709;
                9'd162: quarter_sine = 12'sd1716;
                9'd163: quarter_sine = 12'sd1723;
                9'd164: quarter_sine = 12'sd1729;
                9'd165: quarter_sine = 12'sd1736;
                9'd166: quarter_sine = 12'sd1743;
                9'd167: quarter_sine = 12'sd1749;
                9'd168: quarter_sine = 12'sd1756;
                9'd169: quarter_sine = 12'sd1762;
                9'd170: quarter_sine = 12'sd1769;
                9'd171: quarter_sine = 12'sd1775;
                9'd172: quarter_sine = 12'sd1781;
                9'd173: quarter_sine = 12'sd1787;
                9'd174: quarter_sine = 12'sd1793;
                9'd175: quarter_sine = 12'sd1799;
                9'd176: quarter_sine = 12'sd1805;
                9'd177: quarter_sine = 12'sd1811;
                9'd178: quarter_sine = 12'sd1817;
                9'd179: quarter_sine = 12'sd1823;
                9'd180: quarter_sine = 12'sd1828;
                9'd181: quarter_sine = 12'sd1834;
                9'd182: quarter_sine = 12'sd1840;
                9'd183: quarter_sine = 12'sd1845;
                9'd184: quarter_sine = 12'sd1850;
                9'd185: quarter_sine = 12'sd1856;
                9'd186: quarter_sine = 12'sd1861;
                9'd187: quarter_sine = 12'sd1866;
                9'd188: quarter_sine = 12'sd1871;
                9'd189: quarter_sine = 12'sd1876;
                9'd190: quarter_sine = 12'sd1881;
                9'd191: quarter_sine = 12'sd1886;
                9'd192: quarter_sine = 12'sd1891;
                9'd193: quarter_sine = 12'sd1896;
                9'd194: quarter_sine = 12'sd1901;
                9'd195: quarter_sine = 12'sd1905;
                9'd196: quarter_sine = 12'sd1910;
                9'd197: quarter_sine = 12'sd1914;
                9'd198: quarter_sine = 12'sd1919;
                9'd199: quarter_sine = 12'sd1923;
                9'd200: quarter_sine = 12'sd1927;
                9'd201: quarter_sine = 12'sd1932;
                9'd202: quarter_sine = 12'sd1936;
                9'd203: quarter_sine = 12'sd1940;
                9'd204: quarter_sine = 12'sd1944;
                9'd205: quarter_sine = 12'sd1948;
                9'd206: quarter_sine = 12'sd1951;
                9'd207: quarter_sine = 12'sd1955;
                9'd208: quarter_sine = 12'sd1959;
                9'd209: quarter_sine = 12'sd1962;
                9'd210: quarter_sine = 12'sd1966;
                9'd211: quarter_sine = 12'sd1969;
                9'd212: quarter_sine = 12'sd1973;
                9'd213: quarter_sine = 12'sd1976;
                9'd214: quarter_sine = 12'sd1979;
                9'd215: quarter_sine = 12'sd1983;
                9'd216: quarter_sine = 12'sd1986;
                9'd217: quarter_sine = 12'sd1989;
                9'd218: quarter_sine = 12'sd1992;
                9'd219: quarter_sine = 12'sd1994;
                9'd220: quarter_sine = 12'sd1997;
                9'd221: quarter_sine = 12'sd2000;
                9'd222: quarter_sine = 12'sd2003;
                9'd223: quarter_sine = 12'sd2005;
                9'd224: quarter_sine = 12'sd2008;
                9'd225: quarter_sine = 12'sd2010;
                9'd226: quarter_sine = 12'sd2012;
                9'd227: quarter_sine = 12'sd2015;
                9'd228: quarter_sine = 12'sd2017;
                9'd229: quarter_sine = 12'sd2019;
                9'd230: quarter_sine = 12'sd2021;
                9'd231: quarter_sine = 12'sd2023;
                9'd232: quarter_sine = 12'sd2025;
                9'd233: quarter_sine = 12'sd2027;
                9'd234: quarter_sine = 12'sd2028;
                9'd235: quarter_sine = 12'sd2030;
                9'd236: quarter_sine = 12'sd2032;
                9'd237: quarter_sine = 12'sd2033;
                9'd238: quarter_sine = 12'sd2035;
                9'd239: quarter_sine = 12'sd2036;
                9'd240: quarter_sine = 12'sd2037;
                9'd241: quarter_sine = 12'sd2038;
                9'd242: quarter_sine = 12'sd2039;
                9'd243: quarter_sine = 12'sd2040;
                9'd244: quarter_sine = 12'sd2041;
                9'd245: quarter_sine = 12'sd2042;
                9'd246: quarter_sine = 12'sd2043;
                9'd247: quarter_sine = 12'sd2044;
                9'd248: quarter_sine = 12'sd2045;
                9'd249: quarter_sine = 12'sd2045;
                9'd250: quarter_sine = 12'sd2046;
                9'd251: quarter_sine = 12'sd2046;
                9'd252: quarter_sine = 12'sd2046;
                9'd253: quarter_sine = 12'sd2047;
                9'd254: quarter_sine = 12'sd2047;
                9'd255: quarter_sine = 12'sd2047;
                9'd256: quarter_sine = 12'sd2047;
                default: quarter_sine = 12'sd0;
            endcase
        end
    endfunction
    function signed [11:0] sine;
        input [9:0] angle;
        reg signed [11:0] magnitude;
        begin
            magnitude = quarter_sine(angle[8] ? 9'd256 - {1'b0,angle[7:0]} : {1'b0,angle[7:0]});
            sine = angle[9] ? -magnitude : magnitude;
        end
    endfunction
    function signed [11:0] saturate;
        input signed [24:0] mixed;
        reg signed [24:0] scaled;
        begin
            scaled = mixed >>> 11;
            if(scaled > 25'sd2047) saturate = 12'sd2047;
            else if(scaled < -25'sd2048) saturate = -12'sd2048;
            else saturate = scaled[11:0];
        end
    endfunction
    wire signed [11:0] osc_sin = sine(phase_dbg[31:22]);
    wire signed [11:0] osc_cos = sine(phase_dbg[31:22] + 10'd256);
    reg signed [23:0] ic, qs, qc, is_;
    reg mix_valid;
    wire signed [24:0] rotated_i = {ic[23],ic} + {qs[23],qs};
    wire signed [24:0] rotated_q = {qc[23],qc} - {is_[23],is_};
    always @(posedge sample_clk or negedge rst_n) begin
        if(!rst_n) begin
            ic<=0;qs<=0;qc<=0;is_<=0;mix_valid<=0;
            data_out_i<=0;data_out_q<=0;data_valid<=0;
        end else begin
            ic <= sample_i1 * osc_cos;
            qs <= sample_q1 * osc_sin;
            qc <= sample_q1 * osc_cos;
            is_ <= sample_i1 * osc_sin;
            mix_valid <= sample_valid;
            data_valid <= mix_valid;
            data_out_i <= mix_valid ? saturate(rotated_i) : 12'sd0;
            data_out_q <= mix_valid ? saturate(rotated_q) : 12'sd0;
        end
    end
    // Widen BEFORE negation, including ADC minimum -2048.
    // Positive residual phase -> positive error -> increase derotation.
    wire signed [12:0] wide_i = {data_out_i[11],data_out_i};
    wire signed [12:0] wide_q = {data_out_q[11],data_out_q};
    wire signed [12:0] signed_q = data_out_i[11] ? -wide_q : wide_q;
    wire signed [12:0] signed_i = data_out_q[11] ? -wide_i : wide_i;
    assign error_dbg = {signed_q[12],signed_q} - {signed_i[12],signed_i};
    costas_loop_filter_new #(.KP_SHIFT(KP_SHIFT), .KI_SHIFT(KI_SHIFT),
        .MAX_FREQ_WORD(MAX_FREQ_WORD)) loop_filter (
        .clk(sample_clk), .rst_n(rst_n), .error_in(error_dbg),
        .error_valid(data_valid), .phase_out(phase_dbg),
        .frequency_out(frequency_dbg)
    );
endmodule
