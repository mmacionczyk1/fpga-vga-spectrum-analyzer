`timescale 1ns / 1ps

module twiddle #(
    parameter integer N_FFT = 16,
    parameter integer TWIDDLE_W = 16
)
(
    input wire [$clog2(N_FFT/2)-1:0] addr,
    output wire signed [TWIDDLE_W-1:0] tw_re,
    output wire signed [TWIDDLE_W-1:0] tw_im
);
    reg signed [TWIDDLE_W-1:0] rom_re [0:(N_FFT/2)-1];
    reg signed [TWIDDLE_W-1:0] rom_im [0:(N_FFT/2)-1];

    initial begin
        $readmemh("./mem/twiddle_re.mem", rom_re);
        $readmemh("./mem/twiddle_im.mem", rom_im);
    end

    assign tw_re = rom_re[addr];
    assign tw_im = rom_im[addr];
endmodule