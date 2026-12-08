--=============================================================================
-- File: adc_filter.vhd
-- Description:
--   12-bit ADC sample filter implementing an 8-sample moving average.
--
--   A new sample is accepted when sample_valid = '1'.
--   During the first eight accepted samples the average is calculated using
--   all samples received so far. Once full, the oldest sample
--   is replaced by each new sample.
--
--   The running sum is maintained incrementally:
--       new_sum = old_sum + new_sample                 
--       new_sum = old_sum - oldest_sample + new_sample 
--
--   filtered_valid is asserted for one clock cycle whenever a sample is
--   processed. threshold_exceeded is updated at the same time and indicates
--   whether filtered_value is greater than or equal to threshold.
--
-- Language: VHDL
-- Target: Vivado
--=============================================================================

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity adc_filter is
    port (
        clk               : in  std_logic;
        rst               : in  std_logic;  

        adc_data          : in  unsigned(11 downto 0);
        sample_valid      : in  std_logic;

        threshold         : in  unsigned(11 downto 0);

        filtered_value    : out unsigned(11 downto 0);
        filtered_valid    : out std_logic;
        threshold_exceeded: out std_logic
    );
end entity adc_filter;

architecture rtl of adc_filter is

    constant ADC_WIDTH    : positive := 12;
    constant WINDOW_SIZE  : positive := 8;
    constant SUM_WIDTH    : positive := ADC_WIDTH + 3; 
    constant INDEX_WIDTH  : positive := 3;             

    subtype sample_t is unsigned(ADC_WIDTH - 1 downto 0);
    subtype sum_t    is unsigned(SUM_WIDTH - 1 downto 0);

    type sample_array_t is array (0 to WINDOW_SIZE - 1) of sample_t;

    signal sample_history : sample_array_t := (others => (others => '0'));
    signal write_index    : unsigned(INDEX_WIDTH - 1 downto 0) := (others => '0');
    signal sample_count   : natural range 0 to WINDOW_SIZE := 0;
    signal running_sum    : sum_t := (others => '0');

    signal filtered_value_reg     : sample_t := (others => '0');
    signal filtered_valid_reg     : std_logic := '0';
    signal threshold_exceeded_reg : std_logic := '0';

begin

    filtered_value     <= filtered_value_reg;
    filtered_valid     <= filtered_valid_reg;
    threshold_exceeded <= threshold_exceeded_reg;

    process (clk)
        variable next_sum       : sum_t;
        variable divisor        : positive range 1 to WINDOW_SIZE;
        variable average_value  : sample_t;
        variable oldest_sample  : sample_t;
        variable current_index  : natural range 0 to WINDOW_SIZE - 1;
    begin
        if rising_edge(clk) then

            -- Default output with valid is high for one cycle per sample.
            filtered_valid_reg <= '0';

            if rst = '1' then
                sample_history         <= (others => (others => '0'));
                write_index            <= (others => '0');
                sample_count           <= 0;
                running_sum            <= (others => '0');
                filtered_value_reg     <= (others => '0');
                filtered_valid_reg     <= '0';
                threshold_exceeded_reg <= '0';

            elsif sample_valid = '1' then

                current_index := to_integer(write_index);

                if sample_count < WINDOW_SIZE then
                    -- No old sample needs to be removed.
                    next_sum := running_sum
                                + resize(adc_data, SUM_WIDTH);

                    divisor := sample_count + 1;
                    sample_count <= sample_count + 1;

                else
                    -- Replace the oldest sample in the window.
                    oldest_sample := sample_history(current_index);

                    next_sum := running_sum
                                - resize(oldest_sample, SUM_WIDTH)
                                + resize(adc_data, SUM_WIDTH);

                    divisor := WINDOW_SIZE;
                end if;

                -- Store the incoming sample in the current history location.
                sample_history(current_index) <= adc_data;

                -- Advance the circular buffer write pointer.
                if current_index = WINDOW_SIZE - 1 then
                    write_index <= (others => '0');
                else
                    write_index <= write_index + 1;
                end if;

                -- Update running sum and calculate the integer average.
                running_sum <= next_sum;
                average_value := resize(next_sum / divisor, ADC_WIDTH);

                filtered_value_reg <= average_value;
                filtered_valid_reg <= '1';

                -- Compare the new average against threshold.
                if average_value >= threshold then
                    threshold_exceeded_reg <= '1';
                else
                    threshold_exceeded_reg <= '0';
                end if;

            end if;
        end if;
    end process;

end architecture rtl;
