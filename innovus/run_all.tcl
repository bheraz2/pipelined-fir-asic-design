# =============================================================================
# File   : innovus/scripts/run_all.tcl
# Purpose: Execute the complete Innovus P&R flow in a single batch run
#          Sources each stage script in order, saving a checkpoint after each.
#
# Run    : innovus -batch -files innovus/scripts/run_all.tcl \
#                  -log innovus/output/innovus_run_all.log
# =============================================================================

set SCRIPT_DIR [file dirname [file normalize [info script]]]

puts "\n\n╔══════════════════════════════════════════════════════╗"
puts   "║   fir4 Innovus P&R Flow — run_all.tcl               ║"
puts   "╚══════════════════════════════════════════════════════╝\n"

# ─── Stage 1: Initialize design (import netlist + tech) ───────────────────────
puts "\n========== STAGE 1 / 6 : INIT =========="
source ${SCRIPT_DIR}/01_init.tcl

# ─── Stage 2: Floorplan + power planning ──────────────────────────────────────
puts "\n========== STAGE 2 / 6 : FLOORPLAN =========="
source ${SCRIPT_DIR}/02_floorplan.tcl

# ─── Stage 3: Placement + pre-CTS opt ────────────────────────────────────────
puts "\n========== STAGE 3 / 6 : PLACEMENT =========="
source ${SCRIPT_DIR}/03_place.tcl

# ─── Stage 4: Clock tree synthesis + post-CTS opt ─────────────────────────────
puts "\n========== STAGE 4 / 6 : CTS =========="
source ${SCRIPT_DIR}/04_cts.tcl

# ─── Stage 5: Routing + post-route opt + filler + DRC ────────────────────────
puts "\n========== STAGE 5 / 6 : ROUTING =========="
source ${SCRIPT_DIR}/05_route.tcl

# ─── Stage 6: Signoff — extraction, timing, GDS, DEF ─────────────────────────
puts "\n========== STAGE 6 / 6 : SIGNOFF =========="
source ${SCRIPT_DIR}/06_signoff.tcl

puts "\n\n╔══════════════════════════════════════════════════════╗"
puts   "║   P&R FLOW COMPLETE                                  ║"
puts   "╚══════════════════════════════════════════════════════╝\n"

# ─── Open the final layout in the GUI ────────────────────────────────────────
# `win` is a no-op in -batch mode (no DISPLAY) and opens the layout viewer
# when Innovus was launched interactively. Wrap in catch so batch runs don't
# fail if the GUI is unavailable.
puts "\n=== Opening layout viewer (win) ==="
catch { win }
catch { fit }
