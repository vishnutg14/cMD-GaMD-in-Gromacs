#!/usr/bin/bash

set -e

# Basic settings (edit GROMACS to match your run.sh)
GROMACS="pathtogromacs"
CMD_PREFIX="cMD/md_50ns"
GAMD_PREFIX="gamd_prod/gamd_prod"
OUT="analysis"

mkdir -p $OUT/cMD $OUT/gamd $OUT/plots

# ------------------------------------------------------------------
# 1. cMD Analysis
# ------------------------------------------------------------------
echo "Starting cMD Analysis"

# Remove PBC jumps and center on Protein (1 = Protein, 0 = System)
printf "1\n0\n" | $GROMACS trjconv -s ${CMD_PREFIX}.tpr -f ${CMD_PREFIX}.xtc -o $OUT/cMD/traj_pbc.xtc -pbc mol -center -ur compact

# Backbone RMSD (4 = Backbone)
printf "4\n4\n" | $GROMACS rms -s ${CMD_PREFIX}.tpr -f $OUT/cMD/traj_pbc.xtc -o $OUT/cMD/rmsd_backbone.xvg -tu ns

# Per-residue C-alpha RMSF (3 = C-alpha)
printf "3\n" | $GROMACS rmsf -s ${CMD_PREFIX}.tpr -f $OUT/cMD/traj_pbc.xtc -o $OUT/cMD/rmsf_ca.xvg -res

# Radius of gyration (1 = Protein)
printf "1\n" | $GROMACS gyrate -s ${CMD_PREFIX}.tpr -f $OUT/cMD/traj_pbc.xtc -o $OUT/cMD/gyrate.xvg

# Solvent Accessible Surface Area (1 = Protein)
printf "1\n" | $GROMACS sasa -s ${CMD_PREFIX}.tpr -f $OUT/cMD/traj_pbc.xtc -o $OUT/cMD/sasa.xvg -tu ns

# Protein-Protein Hydrogen Bonds (1 = Protein)
printf "1\n1\n" | $GROMACS hbond -s ${CMD_PREFIX}.tpr -f $OUT/cMD/traj_pbc.xtc -num $OUT/cMD/hbond.xvg -tu ns

# 2D PCA on Backbone (4 = Backbone)
printf "4\n4\n" | $GROMACS covar -s ${CMD_PREFIX}.tpr -f $OUT/cMD/traj_pbc.xtc -o $OUT/cMD/eigenval.xvg -v $OUT/cMD/eigenvec.trr -av $OUT/cMD/average.pdb
printf "4\n4\n" | $GROMACS anaeig -s ${CMD_PREFIX}.tpr -f $OUT/cMD/traj_pbc.xtc -v $OUT/cMD/eigenvec.trr -first 1 -last 2 -2d $OUT/cMD/pca_2d.xvg

# Energy terms
printf "Potential\nTemperature\nPressure\n0\n" | $GROMACS energy -f ${CMD_PREFIX}.edr -o $OUT/cMD/energy.xvg

# ------------------------------------------------------------------
# 2. GaMD Analysis
# ------------------------------------------------------------------
echo "Starting GaMD Analysis"

# Remove PBC jumps and center on Protein (1 = Protein, 0 = System)
printf "1\n0\n" | $GROMACS trjconv -s ${GAMD_PREFIX}.tpr -f ${GAMD_PREFIX}.xtc -o $OUT/gamd/traj_pbc.xtc -pbc mol -center -ur compact

# Backbone RMSD (4 = Backbone)
printf "4\n4\n" | $GROMACS rms -s ${GAMD_PREFIX}.tpr -f $OUT/gamd/traj_pbc.xtc -o $OUT/gamd/rmsd_backbone.xvg -tu ns

# Per-residue C-alpha RMSF (3 = C-alpha)
printf "3\n" | $GROMACS rmsf -s ${GAMD_PREFIX}.tpr -f $OUT/gamd/traj_pbc.xtc -o $OUT/gamd/rmsf_ca.xvg -res

# Radius of gyration (1 = Protein)
printf "1\n" | $GROMACS gyrate -s ${GAMD_PREFIX}.tpr -f $OUT/gamd/traj_pbc.xtc -o $OUT/gamd/gyrate.xvg

# Solvent Accessible Surface Area (1 = Protein)
printf "1\n" | $GROMACS sasa -s ${GAMD_PREFIX}.tpr -f $OUT/gamd/traj_pbc.xtc -o $OUT/gamd/sasa.xvg -tu ns

# Protein-Protein Hydrogen Bonds (1 = Protein)
printf "1\n1\n" | $GROMACS hbond -s ${GAMD_PREFIX}.tpr -f $OUT/gamd/traj_pbc.xtc -num $OUT/gamd/hbond.xvg -tu ns

# 2D PCA on Backbone (4 = Backbone)
printf "4\n4\n" | $GROMACS covar -s ${GAMD_PREFIX}.tpr -f $OUT/gamd/traj_pbc.xtc -o $OUT/gamd/eigenval.xvg -v $OUT/gamd/eigenvec.trr -av $OUT/gamd/average.pdb
printf "4\n4\n" | $GROMACS anaeig -s ${GAMD_PREFIX}.tpr -f $OUT/gamd/traj_pbc.xtc -v $OUT/gamd/eigenvec.trr -first 1 -last 2 -2d $OUT/gamd/pca_2d.xvg

# Energy terms
printf "Potential\nTemperature\nPressure\n0\n" | $GROMACS energy -f ${GAMD_PREFIX}.edr -o $OUT/gamd/energy.xvg

# ------------------------------------------------------------------
# 3. Comparison Plots & Summary
# ------------------------------------------------------------------
echo "Generating Comparison Plots"

python3 plot_comparison.py --cmd-dir $OUT/cMD --gamd-dir $OUT/gamd --out-dir $OUT/plots

echo "ALL DONE"
