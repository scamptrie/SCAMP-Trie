`timescale 1ns / 1ps

module top(
    input clk,
    input valid,
    input [127:0] ip,
    output [7:0] nexthop,
    output nexthop_valid
);
    route route_inst (
        .clk(clk),
        .valid(valid),
        .ip(ip),
        .nexthop(nexthop),
        .nexthop_valid(nexthop_valid)
    );
    
endmodule