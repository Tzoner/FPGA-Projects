--=============================================================================
-- File: adc_filter_tb.vhd
-- Description:
--   Self-checking testbench for adc_filter.vhd.
--
--   The testbench:
--     * Generates a 10 ns clock.
--     * Applies a synchronous reset.
--     * Sends ADC samples with sample_valid.
--     * Maintains an independent 8 sample reference window.
--     * Checks filtered_value, filtered_valid and threshold_exceeded.
--     * Exercises initial filling, window rollover, threshold crossings,
--       minimum/maximum input values and idle cycles.
--
-- Language: VHDL
-- Simulator: Vivado
--=============================================================================

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity adc_filter_tb is
end entity adc_filter_tb;

architecture sim of adc_filter_tb is

    constant CLK_PERIOD  : time := 10 ns;
    constant ADC_WIDTH   : positive := 12;
    constant WINDOW_SIZE : positive := 8;

    signal clk                : std_logic := '0';
    signal rst                : std_logic := '0';
    signal adc_data           : unsigned(ADC_WIDTH - 1 downto 0) :=
                                (others => '0');
    signal sample_valid       : std_logic := '0';
    signal threshold          : unsigned(ADC_WIDTH - 1 downto 0) :=
                                (others => '0');

    signal filtered_value     : unsigned(ADC_WIDTH - 1 downto 0);
    signal filtered_valid     : std_logic;
    signal threshold_exceeded : std_logic;

begin

    ---------------------------------------------------------------------------
    -- Device under test
    ---------------------------------------------------------------------------
    dut : entity work.adc_filter
        port map (
            clk                 => clk,
            rst                 => rst,
            adc_data            => adc_data,
            sample_valid        => sample_valid,
            threshold           => threshold,
            filtered_value      => filtered_value,
            filtered_valid      => filtered_valid,
            threshold_exceeded  => threshold_exceeded
        );

    ---------------------------------------------------------------------------
    -- Clock generation: 100 MHz (10 ns period)
    ---------------------------------------------------------------------------
    clk <= not clk after CLK_PERIOD / 2;

    ---------------------------------------------------------------------------
    -- Test stimulus and reference model
    ---------------------------------------------------------------------------
    stimulus : process

        type history_t is array (0 to WINDOW_SIZE - 1) of integer range 0 to 4095;

        variable model_history : history_t := (others => 0);
        variable model_count   : natural range 0 to WINDOW_SIZE := 0;
        variable model_index   : natural range 0 to WINDOW_SIZE - 1 := 0;
        variable model_sum     : integer := 0;
        variable expected_avg  : integer := 0;
        variable test_number   : natural := 0;

        -- Apply one ADC sample and compare DUT against reference model.
        procedure apply_sample (
            constant sample_value     : in integer;
            constant threshold_value  : in integer
        ) is
            variable expected_sum : integer;
            variable divisor      : positive;
        begin
            assert sample_value >= 0 and sample_value <= 4095
                report "Testbench error: ADC sample outside 12-bit range"
                severity failure;

            assert threshold_value >= 0 and threshold_value <= 4095
                report "Testbench error: threshold outside 12-bit range"
                severity failure;

            -- Drive inputs away from the active clock edge.
            wait until falling_edge(clk);
            adc_data <= to_unsigned(sample_value, ADC_WIDTH);
            threshold <= to_unsigned(threshold_value, ADC_WIDTH);
            sample_valid <= '1';

            -- Update the reference model.
            if model_count < WINDOW_SIZE then
                expected_sum := model_sum + sample_value;
                model_count := model_count + 1;
                divisor := model_count;
            else
                expected_sum := model_sum - model_history(model_index)
                                + sample_value;
                divisor := WINDOW_SIZE;
            end if;

            model_history(model_index) := sample_value;
            model_index := (model_index + 1) mod WINDOW_SIZE;
            model_sum := expected_sum;
            expected_avg := expected_sum / divisor;

            -- Wait for DUT to sample input, then allow signal updates.
            wait until rising_edge(clk);
            wait for 1 ns;

            test_number := test_number + 1;

            assert filtered_valid = '1'
                report "Test " & integer'image(test_number) &
                       ": filtered_valid was not asserted"
                severity error;

            assert to_integer(filtered_value) = expected_avg
                report "Test " & integer'image(test_number) &
                       ": expected filtered_value=" &
                       integer'image(expected_avg) &
                       ", got " & integer'image(to_integer(filtered_value))
                severity error;

            if expected_avg >= threshold_value then
                assert threshold_exceeded = '1'
                    report "Test " & integer'image(test_number) &
                           ": threshold_exceeded should be 1"
                    severity error;
            else
                assert threshold_exceeded = '0'
                    report "Test " & integer'image(test_number) &
                           ": threshold_exceeded should be 0"
                    severity error;
            end if;

            report "PASS: sample " & integer'image(test_number) &
                   ", input=" & integer'image(sample_value) &
                   ", average=" & integer'image(expected_avg)
                severity note;

            -- DEASSRT valid before the next sample.
            wait until falling_edge(clk);
            sample_valid <= '0';
            wait until rising_edge(clk);
            wait for 1 ns;

            assert filtered_valid = '0'
                report "filtered_valid should return low when no sample is valid"
                severity error;
        end procedure;

    begin

        report "Starting ADC filter verification" severity note;

        -----------------------------------------------------------------------
        -- Test 1: apply synchronous reset
        -----------------------------------------------------------------------
        wait until falling_edge(clk);
        rst <= '1';
        sample_valid <= '0';
        adc_data <= (others => '0');
        threshold <= to_unsigned(1000, ADC_WIDTH);

        wait until rising_edge(clk);
        wait for 1 ns;

        assert filtered_value = to_unsigned(0, ADC_WIDTH)
            report "Reset check failed: filtered_value is not zero"
            severity error;

        assert filtered_valid = '0'
            report "Reset check failed: filtered_valid is not zero"
            severity error;

        assert threshold_exceeded = '0'
            report "Reset check failed: threshold_exceeded is not zero"
            severity error;

        rst <= '0';
        report "PASS: reset check" severity note;

        -----------------------------------------------------------------------
        -- Test 2: initialise window fill (1 to 8 samples)
        -- Expected averages: 100, 150, 200, 250, 300, 350, 400, 450
        -----------------------------------------------------------------------
        apply_sample(100, 300);
        apply_sample(200, 300);
        apply_sample(300, 300);
        apply_sample(400, 300);
        apply_sample(500, 300);
        apply_sample(600, 300);
        apply_sample(700, 300);
        apply_sample(800, 300);

        -----------------------------------------------------------------------
        -- Test 3: Circular buffer rollover
        -- The oldest sample is removed as each new sample arrives
        -----------------------------------------------------------------------
        apply_sample(900, 550);
        apply_sample(1000, 600);
        apply_sample(1100, 700);
        apply_sample(1200, 800);

        -----------------------------------------------------------------------
        -- Test 4: Boundary values and threshold comparisons
        -----------------------------------------------------------------------
        apply_sample(0, 500);
        apply_sample(4095, 500);
        apply_sample(0, 1000);
        apply_sample(4095, 1000);

        -----------------------------------------------------------------------
        -- Test 5: Repeated values and further window rollover
        -----------------------------------------------------------------------
        apply_sample(2048, 1500);
        apply_sample(2048, 1500);
        apply_sample(2048, 1500);
        apply_sample(2048, 1500);
        apply_sample(2048, 1500);
        apply_sample(2048, 1500);
        apply_sample(2048, 1500);
        apply_sample(2048, 1500);
        apply_sample(2048, 2048);

        -----------------------------------------------------------------------
        -- Finish simulation
        -----------------------------------------------------------------------
        report "============================================" severity note;
        report "ADC FILTER TESTBENCH COMPLETED" severity note;
        report "Total samples checked: " & integer'image(test_number)
            severity note;
        report "All test scenarios completed." severity note;
        report "============================================" severity note;

        wait;
    end process;

end architecture sim;
