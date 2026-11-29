# SCAMP-Trie FPGA reference implementation for Virtex-7 690T

The SystemVerilog module `route` implements the SCAMP-Trie IPv6 lookup pipeline
and is the synthesis top. `top.sv` wraps `route` and exposes the same ports.

## Recreate the project

Use Vivado 2018.3 with Virtex-7 device support for `xc7vx690tffg1927-2`.
From the repository root, run the following in a shell with Vivado on `PATH`.

```sh
mkdir -p build
cd build
vivado -mode batch -source ../FPGA/690T/create_project.tcl
```

Open `build/scamp_trie_690t/scamp_trie_690t.xpr` from the repository root.
The script imports the 12 RTL files and generates `clock.xdc`, which sets a
4.000 ns target period (250 MHz) on `clk`. Supply the pin assignments and
external I/O delay constraints for your board.

## Lookup interface

| Port | Direction | Purpose |
| --- | --- | --- |
| `clk` | Input | Core clock |
| `ip[127:0]` | Input | IPv6 address to look up |
| `valid` | Input | Marks the address on `ip` as valid |
| `nexthop[7:0]` | Output | Next-hop value |
| `nexthop_valid` | Output | Marks the value on `nexthop` as valid |

The RTL initializes the hash tables, node tables, next-hop bitmap, and next-hop
table to zero.
