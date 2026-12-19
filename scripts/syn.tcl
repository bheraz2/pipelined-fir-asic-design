# =============================================================================
# File   : scripts/syn.tcl
# Tool   : Cadence Genus Synthesis Solution
# Design : fir4  —  4-tap symmetric FIR, gpdk045 standard cells
#
# Flow:
#   1. setup.tcl     — library / LEF paths
#   2. read_rtl.tcl  — analyze + elaborate RTL
#   3. read_sdc      — apply timing constraints
#   4. syn_generic   — technology-independent optimization
#   5. syn_map       — map to gpdk045 cells
#   6. syn_opt       — post-map timing / area optimization
#   7. reports       — timing, area, power, QoR, gates
#   8. write outputs — netlist, SDC, DB, SDF
#
# Run (batch):
#   genus -batch -f scripts/syn.tcl -log output/genus_fir4.log
#
# Run (GUI / interactive):
#   genus -f scripts/syn.tcl
# =============================================================================

# ─── 1. Library / environment setup ──────────────────────────────────────────
source [file join [file dirname [info script]] setup.tcl]

# ─── 2. Read and elaborate RTL ────────────────────────────────────────────────
source [file join [file dirname [info script]] read_rtl.tcl]

# ─── 3. Apply timing constraints ─────────────────────────────────────────────
puts "\n=== Applying SDC constraints ==="
read_sdc ${PROJECT_DIR}/constraints/fir4.sdc

# ─── 4. Synthesis effort knobs ────────────────────────────────────────────────
set_db syn_generic_effort  high
set_db syn_map_effort      high
set_db syn_opt_effort      high

# Disable retiming: prevents syn_opt from moving logic across register
# boundaries. Required for the pre-normalized FIR (fir4) where the
# >>>3 normalization is intentionally split across pipeline stages.
# Without this, Genus merges (a>>>3)+(b>>>3) back into (a+b)>>>3
# which changes the arithmetic (truncation vs exact rounding) and
# causes 4 DFF mismatches in LEC at p3_total_reg[5..8].
#
# Genus 25.x attribute name is `retime`; older versions used
# `syn_opt_retime`. Try both; catch silently if neither exists.
# Disable retiming + auto-ungrouping so Genus preserves the fir4_stage2
# hierarchy boundary. Without this, Genus could flatten the sub-module
# and merge the >>>3 normalization with the stage 3 adder, changing
# the arithmetic from truncated to exact (4-DFF LEC mismatch).
catch { set_db retime false }
catch { set_db syn_opt_retime false }
catch { set_db auto_ungroup none }

# ─── 4b. DFT setup — muxed scan insertion during syn_map ────────────────────
# Creates scan_en / test_mode top-level ports; scan_in / scan_out are added
# automatically by connect_scan_chains.  Functional clk is reused as the
# scan shift clock.
puts "\n=== DFT setup (muxed scan) ==="
set_db dft_scan_style        muxed_scan

# Ports already exist in RTL (fir4.sv); tie define_dft to the real ports.
define_dft shift_enable -name scan_en   -active high [get_ports scan_en]
define_dft test_mode    -name test_mode -active high [get_ports test_mode]
define_dft test_clock   -name clk                    [get_ports clk]

# ─── 5. syn_generic — technology-independent Boolean optimization ─────────────
puts "\n=== syn_generic (technology-independent) ==="
syn_generic

# ─── 6. syn_map — map to gpdk045 standard cells ──────────────────────────────
puts "\n=== syn_map (map to gpdk045 cells) ==="
syn_map

# ─── 7. syn_opt — post-map timing and area optimization ──────────────────────
puts "\n=== syn_opt (timing / area optimization) ==="
# Use bare syn_opt (no flag).
# syn_opt -logical triggers ispatial_single_corner license (not available on this server).
# Bare syn_opt runs the legacy logical-only path — prints SYNTH-33 deprecation warning
# but completes successfully and produces identical results for this design.
syn_opt

# ─── 7b. Scan stitching + scan DEF for Innovus ──────────────────────────────
# connect_scan_chains wires all SDFFRHQX4 instances into one (or more) chains
# and creates the scan_in / scan_out top ports. The scan DEF tells Innovus
# the exact chain structure so IMPSP-9099 does not fire during placement.
puts "\n=== Scan chain stitching ==="
check_dft_rules

# syn_map produced regular DFFRHQX4; convert_to_scan swaps every DFT-clean
# flop for its scan equivalent (SDFFRHQX4) so connect_scan_chains has
# something to stitch (avoids DFT-415 / DFT-512 warnings).
convert_to_scan

# ─── Bind the scan chain to the RTL scan_in / scan_out ports ────────────────
# fir4.sv leaves scan_in / scan_out undriven, so Genus can wire them directly
# to the first / last SDFFRHQX4 Q pins. An explicit define_dft scan_chain
# (vs. connect_scan_chains -auto_create_chains) keeps port names stable across
# runs, so Innovus editPin in 02_floorplan.tcl never has to chase renamed
# DFT_sdi_*/DFT_sdo_* ports.
# Genus elaboration ties every undriven bit of an output port to logic 0,
# so scan_out shows up to the DFT engine as "already connected" even though
# the RTL leaves it empty. -non_shared_output tells Genus the port is
# dedicated to the scan chain and the tie-0 may be replaced with the last
# flop Q. (Without the flag: DFT-150 "Scan data out 'scan_out' is already
# connected" — see output/genus_fir4.log.)
define_dft scan_chain -name fir4_chain1 \
                      -sdi scan_in      \
                      -sdo scan_out     \
                      -non_shared_output \
                      -shift_enable scan_en

connect_scan_chains     ;# honour fir4_chain1; no new ports minted

catch { report_scan_chains > ${OUT_DIR}/${DESIGN_NAME}_scan.rpt }
write_scandef > ${OUT_DIR}/${DESIGN_NAME}_scan.def

# ─── 8. Reports ───────────────────────────────────────────────────────────────
# Each report is wrapped in catch so a bad option never aborts the flow
# before write_hdl / write_sdc.
puts "\n=== Generating reports ==="

catch {
    report_timing  -max_paths 10 -path_type full_clock \
                   > ${OUT_DIR}/${DESIGN_NAME}_timing.rpt
}

# -hier removed (not valid in Genus 25.x); use -detail for per-cell breakdown
catch {
    report_area    -detail \
                   > ${OUT_DIR}/${DESIGN_NAME}_area.rpt
}

catch {
    report_power   -by_hierarchy \
                   > ${OUT_DIR}/${DESIGN_NAME}_power.rpt
}

catch {
    report_gates   > ${OUT_DIR}/${DESIGN_NAME}_gates.rpt
}

catch {
    report_qor     > ${OUT_DIR}/${DESIGN_NAME}_qor.rpt
}

# Quick console summary
puts "\n=== QoR Summary ==="
catch { report_timing  -max_paths 1 }
catch { report_area }
catch { report_qor }

# ─── 8b. Remove assign statements from netlist ───────────────────────────────
# The RTL sign-extension assign y = {{3{s3_result[7]}}, s3_result} creates
# multi-port nets that Genus writes as Verilog `assign` statements.
# Genus 25.x: use the remove_assigns attribute + command.
puts "\n=== Removing assign statements ==="
set_db / .remove_assigns true
remove_assigns_without_optimization

# Protect the assign-fix buffers from Innovus optDesign removal
catch {
    set_db [get_cells rm_assigns_buf_*] .dont_touch true
    puts "  dont_touch set on [llength [get_cells rm_assigns_buf_*]] assign-fix buffers"
}

# ─── 9. Write outputs ─────────────────────────────────────────────────────────
puts "\n=== Writing outputs ==="

# Gate-level Verilog netlist  (input to Innovus P&R)
write_hdl  > ${OUT_DIR}/${DESIGN_NAME}_netlist.v

# Back-annotated SDC  (input to Innovus P&R)
write_sdc  > ${OUT_DIR}/${DESIGN_NAME}_out.sdc

# Genus database  (for incremental runs / ECO flows)
write_db     ${OUT_DIR}/${DESIGN_NAME}.db

# SDF for gate-level simulation
catch {
    write_sdf  -timescale ns \
               -nonegchecks  \
               > ${OUT_DIR}/${DESIGN_NAME}.sdf
}

puts "\n=== Synthesis complete ==="
puts "  Netlist : ${OUT_DIR}/${DESIGN_NAME}_netlist.v"
puts "  SDC     : ${OUT_DIR}/${DESIGN_NAME}_out.sdc"
puts "  DB      : ${OUT_DIR}/${DESIGN_NAME}.db"
puts "  SDF     : ${OUT_DIR}/${DESIGN_NAME}.sdf"
puts "  Reports : ${OUT_DIR}/${DESIGN_NAME}_*.rpt"
