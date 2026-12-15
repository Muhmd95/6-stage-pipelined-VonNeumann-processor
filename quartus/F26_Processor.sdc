# Provisional 50 MHz clock target; verify the physical DE1-SoC pin mapping.
create_clock -name clk -period 20.000 [get_ports {clk}]
