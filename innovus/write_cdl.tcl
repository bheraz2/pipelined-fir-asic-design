# =============================================================================
# File   : innovus/scripts/write_cdl.tcl
# Purpose: Export CDL (Circuit Description Language) netlist from the final
#          Innovus database — this becomes the schematic reference for PVS LVS
#
# Run    : innovus -batch -files innovus/scripts/write_cdl.tcl \
#                  -log innovus/output/write_cdl.log
# =============================================================================

set PROJECT_DIR  [file normalize [file join [file dirname [info script]] ../..]]
set INV_OUT      ${PROJECT_DIR}/innovus/output
set CDL_DIR      ${PROJECT_DIR}/cdl
set DESIGN_NAME  "fir4"

# ─── Restore final signoff database ──────────────────────────────────────────
restoreDesign ${INV_OUT}/${DESIGN_NAME}_signoff.enc ${DESIGN_NAME}

# =============================================================================
# Write CDL netlist
#   -includePhysicalCells : includes filler cells (needed for LVS)
#   -flat                 : flat netlist — easier for PVS LVS
# =============================================================================
puts "\n=== Writing CDL netlist for LVS ==="

saveNetlist \
    -format         cdl               \
    -includePhysicalCells             \
    -flat                             \
    ${CDL_DIR}/${DESIGN_NAME}.cdl

puts "  CDL : ${CDL_DIR}/${DESIGN_NAME}.cdl"
puts "\n=== write_cdl.tcl complete ==="
