# $\textbf{fpga-vga-spectrum-analyzer}$

## 1. Project Information

| Parameter | Description |
|---|---|
| Author | Maksymilian Macionczyk |
| University | AGH University of Krakow |
| Course | Digital Systems Design |
| Academic Year | 2026/2027 |
| HDL | Verilog |
| Development Environment | Icarus Verilog, GTKwave|
| Hardware Platform | Digilent Nexys A7 |
| FPGA Device | Xilinx	XC7A100T |
| Project Status | In Progress |

## 2. Project Overview

The goal of the project is a real-time spectrum analyzer implemented using an FPGA and displayed on a VGA monitor.

## 3. Initial Requirements

### Functional Requirements

- **Real-time streaming FFT:** Continuous, pipelined, parametrizable FFT core processing incoming samples without stalling the data stream.
- **Input sampling via XADC:** Acquire analog/input samples through the Artix-7 XADC interface and feed them into the processing pipeline.
- **VGA spectrum display:** Compute spectral magnitude and render the frequency spectrum on a 640x480 @60 Hz VGA monitor in real time.

### Optional Features

- **Configurable input decimation:** Selectable decimation factor via `SW[2:0]` to trade off spanned bandwidth against finer frequency bin spacing.
- **Logarithmic magnitude scale:** Display spectrum amplitude in a logarithmic/dB-like scale to make both strong tones and smaller components readable.
- **Spectrogram / waterfall display mode:** Time-evolving frequency display showing spectral history across frames.

### Technical Requirements

- **System clock frequency:** 100 MHz 
- **Input interfaces:**
  - Data stream: built-in ADC module, 1 MSPS
  - Control: on-board slide switches (`SW[2:0]`) selecting decimation factor
- **Output interfaces:** 12-bit RGB VGA 
- **External peripherals:** On-board VGA connector, slide switches, XADC
- **Other constraints:**
  - Twiddle ROM loaded from `./mem/` via `$readmemh`, generated beforehand using `./util/generate_twiddle.py`

## 4. System Architecture

Provide a block diagram of the proposed system.

Describe the main HDL modules, their responsibilities,
and the interfaces between them.

| Module | Description |
|---|---|
| `top` | Top-level module |
| `BF2` | Radix-2 butterfly diagram computing |
| `R2SDF_stage` | Radix-2 Single-path Delay Feedback stage with feedback FIFO and output multiplexing|
| `twiddle` | Twiddle factor ROM |
| `FFT_core` | Top of the FFT, generates $log_2(N)$ R2SDF stages, twiddle addressing |
## 5. Simulation and Verification

Testbenches for every HDL module.
| Module | Tests |
|---|---|
| `tb_BF2` | Self-checking against mathematical model, timing coherency (valid_in, valid_out), continuous and non-continuous data flow, edge cases |
| `tb_R2SDF_stage` | |
| `tb_twiddle` | Self-checking vs mathematical model |
| `tb_FFT_core` | Self-checking vs mathematical model |


<!--
## 6. FPGA Implementation Results

| Parameter | Result |
|---|---|
| LUT utilization | TBD |
| Flip-flop utilization | TBD |
| Block RAM utilization | TBD |
| DSP utilization | TBD |
| Target clock frequency | TBD |
| Worst Negative Slack (WNS) | TBD |
| Timing constraints met | Yes / No |

## 7. References and External Resources

List all external resources used in the project:

- Documentation and datasheets
- Application notes
- Tutorials
- External HDL modules and IP cores
- Other relevant sources
-->