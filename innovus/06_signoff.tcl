# =============================================================================
# File   : innovus/scripts/06_signoff.tcl
# Purpose: Final signoff — timing ECO, RC extraction, write GDS/DEF/netlist
#
# Signoff flow:
#   1. RC extraction  (QRC or Quantus)
#   2. Final timing   (report setup + hold on all views)
#   3. Write SPEF     (for external STA with Tempus)
#   4. Write GDS      (for DRC/LVS with Calibre / PVS)
#   5. Write DEF      (for handoff / archive)
#   6. Write netlist  (final gate-level for LVS)
#
# Run    : innovus -batch -files innovus/scripts/06_signoff.tcl \
#                  -log innovus/output/06_signoff.log
# =============================================================================

set PROJECT_DIR  [file normalize [file join [file dirname [info script]] ../..]]
set INV_OUT      ${PROJECT_DIR}/innovus/output
set GDS_DIR      ${PROJECT_DIR}/gds
set DESIGN_NAME  "fir4"

# ─── Restore routed database ──────────────────────────────────────────────────
if {[catch {dbGet top.name} top] || $top ne ${DESIGN_NAME}} {
    restoreDesign ${INV_OUT}/${DESIGN_NAME}_route.enc ${DESIGN_NAME}
}

set CAP_TABLE    ${PROJECT_DIR}/captable/cln28hpl_1p10m+alrdl_5x2yu2yz_typical.capTbl
set QRC_TECH     ${PROJECT_DIR}/QRC_Tech/gpdk045.tch

# =============================================================================
# 1. RC EXTRACTION  (Quantus postRoute engine with QRC tech file)
#    Uses gpdk045.tch for accurate post-route parasitic extraction.
#    capTbl was used during placement (pre-route); this is the signoff step.
# =============================================================================
puts "\n=== RC Extraction (Quantus / postRoute) ==="

# QRC tech file is already bound to each rc_corner in mmmc.tcl
# (create_rc_corner -qx_tech_file ...); no need to pass it again here.
setExtractRCMode \
    -engine        postRoute  \
    -effortLevel   medium     \
    -coupled       true

extractRC

# =============================================================================
# 2. FINAL TIMING SIGNOFF
# =============================================================================
puts "\n=== Final Timing Reports ==="

# Setup (worst-case slow corner) — -late selects the setup check
report_timing \
    -late                     \
    -view          view_setup \
    -max_paths     20         \
    -path_type     full_clock \
    > ${INV_OUT}/${DESIGN_NAME}_signoff_setup.rpt

# Hold (best-case fast corner) — -early selects the hold check
report_timing \
    -early                    \
    -view          view_hold  \
    -max_paths     20         \
    -path_type     full_clock \
    > ${INV_OUT}/${DESIGN_NAME}_signoff_hold.rpt

# QoR summary — default format is HTML in 25.x; pass -file explicitly
report_qor -file ${INV_OUT}/${DESIGN_NAME}_signoff_qor.rpt

# Power (slow corner -- no typical available; slow is conservative)
report_power   -view view_setup \
               > ${INV_OUT}/${DESIGN_NAME}_signoff_power.rpt

puts "  Setup  : ${INV_OUT}/${DESIGN_NAME}_signoff_setup.rpt"
puts "  Hold   : ${INV_OUT}/${DESIGN_NAME}_signoff_hold.rpt"
puts "  QoR    : ${INV_OUT}/${DESIGN_NAME}_signoff_qor.rpt"
puts "  Power  : ${INV_OUT}/${DESIGN_NAME}_signoff_power.rpt"

# =============================================================================
# 3. WRITE SPEF  (Standard Parasitic Exchange Format)
#    Used by Tempus standalone STA or PrimeTime
# =============================================================================
puts "\n=== Writing SPEF ==="

rcOut \
    -spef          ${INV_OUT}/${DESIGN_NAME}.spef

puts "  SPEF : ${INV_OUT}/${DESIGN_NAME}.spef"

# =============================================================================
# 3b. WRITE SDF  (Standard Delay Format — gate-level simulation)
#     Post-route SDF uses the just-extracted parasitics, so back-annotated
#     GLS reflects the real layout delays. Emit both setup and hold views
#     in a single file (Xcelium selects min/max at elaboration time).
# =============================================================================
puts "\n=== Writing SDF ==="

# Innovus 25.x write_sdf notes:
#   * <file_name> is a POSITIONAL argument (not preceded by a flag).
#   * -view conflicts with -min_view/-max_view/-typ_view; pick one form.
#   * The option is -typ_view, not -typical_view.
#   * There is no -timescale flag; timescale is taken from the library units
#     declared in the .lib (slow_vdd1v0 sets "time_unit : 1ns").
write_sdf \
    -min_view              view_hold     \
    -max_view              view_setup    \
    -typ_view              view_setup    \
    -target_application    verilog       \
    -interconn             all           \
    -setuphold             split         \
    -recrem                split         \
    -nonegchecks                         \
    ${INV_OUT}/${DESIGN_NAME}.sdf

puts "  SDF  : ${INV_OUT}/${DESIGN_NAME}.sdf"

# =============================================================================
# 4. WRITE GDS  (layout stream for DRC/LVS with Calibre or PVS)
# =============================================================================
puts "\n=== Writing GDS ==="

set STREAM_MAP ${PROJECT_DIR}/lef/gsclib045_stream.map
set STREAM_ARGS [list \
    -libName       ${DESIGN_NAME}_lib \
    -structureName ${DESIGN_NAME}     \
    -units         1000               \
    -mode          ALL]
if {[file exists $STREAM_MAP]} {
    lappend STREAM_ARGS -mapFile $STREAM_MAP
} else {
    puts "  Note: $STREAM_MAP not found — using LEF-derived layer map"
}
eval streamOut $STREAM_ARGS ${GDS_DIR}/${DESIGN_NAME}.gds

puts "  GDS : ${GDS_DIR}/${DESIGN_NAME}.gds"

# =============================================================================
# 5. WRITE DEF  (Design Exchange Format — full chip)
# =============================================================================
puts "\n=== Writing DEF ==="

defOut \
    -routing \
    -floorplan \
    -netlist   \
    ${INV_OUT}/${DESIGN_NAME}_final.def

puts "  DEF : ${INV_OUT}/${DESIGN_NAME}_final.def"

# =============================================================================
# 6. WRITE FINAL GATE-LEVEL NETLIST  (for LVS / simulation)
# =============================================================================
puts "\n=== Writing Final Netlist ==="

# Remove any assign statements reintroduced by Innovus optimization.
# Genus inserted buffers via remove_assigns_without_optimization, but
# Innovus optDesign may optimize them away. Re-apply before writing.
catch { set_db / .remove_assigns true }
catch { remove_assigns_without_optimization }

saveNetlist ${INV_OUT}/${DESIGN_NAME}_final_netlist.v

puts "  Netlist : ${INV_OUT}/${DESIGN_NAME}_final_netlist.v"

# =============================================================================
# 7. SAVE FINAL DATABASE
# =============================================================================
saveDesign ${INV_OUT}/${DESIGN_NAME}_signoff.enc

puts "\n=== 06_signoff.tcl complete ==="
puts "\n--- Final output summary ---"
puts "  GDS     : ${GDS_DIR}/${DESIGN_NAME}.gds"
puts "  DEF     : ${INV_OUT}/${DESIGN_NAME}_final.def"
puts "  Netlist : ${INV_OUT}/${DESIGN_NAME}_final_netlist.v"
puts "  SPEF    : ${INV_OUT}/${DESIGN_NAME}.spef"
puts "  SDF     : ${INV_OUT}/${DESIGN_NAME}.sdf"
puts "  DB      : ${INV_OUT}/${DESIGN_NAME}_signoff.enc"
