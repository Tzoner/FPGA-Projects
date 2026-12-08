# ADC moving average filter VHDL verification project

## Overview
This project implements a simple 12 bit ADC moving average filter in VHDL. The filter maintains an 8 sample window and calculates the average as new samples are received.

The main focus of this project is verification, using a self-checking VHDL testbench to check the filter's behaviour under different input conditions.

## Design
- 12 bit ADC input
- 8 sample moving average
- Valid signal to control sample capture
- Configurable threshold comparison
- Synchronous reset

## Verification
The testbench uses an independent reference model to calculate the expected moving average and compare it against the DUT outputs.

The following scenarios are tested:
- Reset behaviour
- Initial filling of the sample window
- Moving window updates and rollover
- Minimum and maximum ADC values
- Repeated input values
- Threshold comparisons

Assertions are used to check the filtered output, valid signal and threshold flag.

## Simulation Results
The testbench completed successfully, with all 25 sample checks passing and no assertion errors.

Waveform captures and simulation results are included in the `Docs/` folder.

## Tools
- VHDL
- Xilinx Vivado 
- XSim 

## Project Structure
- `rtl/` – Filter RTL
- `testbench/` – Self checking VHDL testbench
- `simulation/` – Waveform configuration 
- `Docs/` – Test results and waveform screenshots
