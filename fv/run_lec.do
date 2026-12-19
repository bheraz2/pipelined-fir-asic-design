// =============================================================================
// File    : fv/fir4/run_lec.do
// Tool    : Cadence Conformal LEC (lec)
// Purpose : Prove logical equivalence between RTL and post-P&R netlist.
// Golden  : RTL fir4.sv
// Revised : Innovus signoff netlist fir4_final_netlist.v
// =============================================================================

// ---------- Setup ------------------------------------------------------------
set undefined cell black_box -both
set log file reports/lec_rtl_vs_final.log -replace

// ---------- Technology libraries --------------------------------------------
read library                                              \
    -liberty -both                                        \
    -statetable                                           \
    ../../lib/slow_vdd1v0_basicCells.lib                  \
    ../../lib/slow_vdd1v0_multibitsDFF.lib                \
    ../../lib/fast_vdd1v0_basicCells.lib                  \
    ../../lib/fast_vdd1v0_multibitsDFF.lib

// ---------- GOLDEN : RTL -----------------------------------------------------
read design -sv -golden -replace ../../rtl/fir4.sv

// ---------- REVISED : Final post-P&R netlist ---------------------------------
read design -verilog -revised -replace ../../innovus/output/fir4_final_netlist.v

// ---------- DFT handling -----------------------------------------------------
add pin constraint 0 scan_en   -golden -revised
add pin constraint 0 test_mode -golden -revised
add pin constraint 0 scan_in   -golden -revised
add ignored outputs scan_out   -golden -revised
set undriven signal 0          -golden -revised

// ---------- Mapping ----------------------------------------------------------
set system mode lec

add compared points -all

// ---------- Compare ----------------------------------------------------------
compare

// ---------- Reports ----------------------------------------------------------
report verification     -verbose                          > reports/lec_rtl_vs_final.rpt
report compare data     -class nonequivalent -class abort >> reports/lec_rtl_vs_final.rpt
report unmapped points  -golden -revised                  >> reports/lec_rtl_vs_final.rpt
report black box                                          >> reports/lec_rtl_vs_final.rpt
report statistics                                         >> reports/lec_rtl_vs_final.rpt

// ---------- Exit -------------------------------------------------------------
exit -f
