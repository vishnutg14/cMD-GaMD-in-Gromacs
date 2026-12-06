<div align="center">

# cMD & GaMD of Lysozyme and LCC in GROMACS

![GROMACS](https://img.shields.io/badge/GROMACS-2021%2B-4b8bbe?style=flat-square)
![Platform](https://img.shields.io/badge/platform-Linux%20%7C%20GPU-black?style=flat-square)

Two self-contained instances of one reproducible GROMACS workflow: hen egg-white lysozyme (PDB [1AKI](https://www.rcsb.org/structure/1AKI)) in [`lysozyme/`](lysozyme/), and the engineered PET-depolymerase cutinase LCC (PDB [6THT](https://www.rcsb.org/structure/6THT)) in [`lcc_sample/`](lcc_sample/). Each prepares its structure, equilibrates it, then runs **50 ns of conventional MD (cMD)** and **50 ns of Gaussian accelerated MD (GaMD)** from an identical starting state.

[Overview](#overview) • [Repository layout](#repository-layout) • [Requirements](#requirements) • [Configuration](#configuration) • [Running](#running) • [Simulation setup](#simulation-setup) • [Outputs](#outputs)

</div>

## Overview

Each sample takes a cleaned protein structure through the standard GROMACS preparation steps (solvation, ionization, minimization, NVT/NPT equilibration), then branches into two production runs that share the same equilibrated coordinates:

- **cMD** — a 50 ns unbiased simulation, serving as the reference.
- **GaMD** — a 1 ns GaMD equilibration (boost parameter collection) followed by a 50 ns production run with dual boost applied. GaMD does not speed up the dynamics itself; it smooths the potential energy surface so that rare conformational states are sampled more often within the same amount of simulation time.

```mermaid
flowchart TD
    A["Cleaned structure<br/>1AKI_clean.pdb or 6THT_apo.pdb"] --> B["Solvation & ionization<br/>(TIP3P, Na+/Cl-)"]
    B --> C["Energy minimization"]
    C --> D["NVT 100 ps<br/>298 K, position restraints"]
    D --> E["NPT 500 ps<br/>1 bar, position restraints"]
    E --> F["cMD 50 ns"]
    E --> G["GaMD equilibration 1 ns"]
    G --> H["GaMD production 50 ns<br/>dual boost"]
```

## Repository layout

```
.
├── lysozyme/               # self-contained instance for lysozyme (1AKI)
│   ├── run.sh              # simulation pipeline — run from inside lysozyme/
│   ├── analyze.sh          # cMD vs GaMD analysis pipeline
│   ├── plot_comparison.py  # comparison plots & summary CSV generator
│   ├── inputs/             # .mdp and gamd.in parameter files
│   └── structures/
│       ├── 1AKI.pdb        # as deposited (waters included)
│       └── 1AKI_clean.pdb  # protein only — used by the script
└── lcc_sample/             # second, fully self-contained instance for LCC
    ├── run.sh              # run from inside lcc_sample/
    ├── analyze.sh          # cMD vs GaMD analysis pipeline
    ├── plot_comparison.py  # comparison plots & summary CSV generator
    ├── inputs/             # same protocol, only the title lines differ
    └── structures/
        ├── 6THT.pdb        # as deposited (ligands + waters included)
        └── 6THT_apo.pdb    # protein only — used by the script
```

Each sample carries its own script, parameter files and structures, and writes its outputs into its own directory tree, so the two runs never touch each other's files.

## Features

- **Fair comparison**: both cMD and GaMD start from the exact same minimized, equilibrated structure.
- **Two systems, one protocol**: [`lcc_sample/`](lcc_sample/) repeats the whole workflow for LCC (6THT, chain A residues 36–293) with numerically identical simulation parameters.
- **Dual-boost GaMD**: `igamd 3` applies boost to the total potential and to dihedral energies, with a target threshold of `σ₀ = 6.0 kcal/mol` for both boost potentials.
- **GPU-offloaded production**: `mdrun` runs with `-nb gpu -pme gpu -bonded gpu -update gpu` (1 MPI rank × 8 OpenMP threads by default).
- **Single-command pipeline**: one `run.sh` drives every stage, aborting on the first failure (`set -e`).
- **Reweighting-ready**: GaMD runs write boost-potential output and restart files needed to recover the canonical distribution and to continue boosted simulations.

## Requirements

- [GROMACS](https://www.gromacs.org/) 2021 or newer, built with GPU support (`C-rescale` barostat and `-update gpu` are used).
- An NVIDIA GPU for the production stages — the script passes GPU-offload flags to `mdrun`.
- A **GaMD-patched GROMACS build** for the accelerated stages. Stock GROMACS rejects the `gamd = yes` option and does not read the `gamd.in` boost-parameter files.
- Bash on Linux.

> [!NOTE]
> You can still run the preparation and cMD stages with a standard GROMACS build — only the `gamd_1` and `gamd_prod` stages require the patched binary.

## Configuration

Edit the variables at the top of [`lysozyme/run.sh`](lysozyme/run.sh) before running:

```bash
PDB="structures/1AKI_clean.pdb"   # input structure
INPUT="inputs"                    # mdp / gamd.in directory
GROMACS="pathtogromacs"           # path to your gmx binary (or mdrun wrapper)

# Threading for the GaMD stages
NTMPI=1
NTOMP=8
PIN=on
```

> [!IMPORTANT]
> `GROMACS` is a placeholder — replace it with the path to your `gmx` executable (e.g. `/opt/gromacs/bin/gmx`) or the pipeline will fail immediately.

The LCC sample has its own copy of the script at [`lcc_sample/run.sh`](lcc_sample/run.sh), pre-set to `PDB="structures/6THT_apo.pdb"` — set its `GROMACS` path as well.

> [!TIP]
> `pdb2gmx` is called without `-ff`, so it prompts for a force field interactively. The `.mdp` files were written for **OPLS/AA**, so select it when prompted, or add `-ff oplsaa -water tip3p` to the `pdb2gmx` call in `run.sh` to make the run fully non-interactive.

## Running

Each script must be run from its own directory, since all paths are relative:

```bash
chmod +x lysozyme/run.sh lysozyme/analyze.sh lcc_sample/run.sh lcc_sample/analyze.sh   # first time only

cd lysozyme && ./run.sh             # lysozyme (1AKI)
cd lcc_sample && ./run.sh           # LCC (6THT)
```

The script prints a timestamp around each `mdrun` call so wall-clock timings are visible in the terminal output, and finishes with `ALL DONE`.

> [!WARNING]
> The script aborts on the first error (`set -e`) and uses a plain `mkdir` for `cMD/`, so re-running a sample in a directory that already contains output stops immediately. Start from a clean checkout, or remove the generated output directories before a re-run.

## Simulation setup

All dynamics run in a **cubic box with 1.2 nm clearance**, periodic boundary conditions, and the **TIP3P** water model. The `.mdp` files under [`lysozyme/inputs/`](lysozyme/inputs/) share the following settings:

| Setting | Value |
| --- | --- |
| Timestep | 2 fs (bonds to H constrained, LINCS) |
| Electrostatics | PME, 1.2 nm cutoff, 4th-order interpolation |
| van der Waals | force-switch 1.0–1.2 nm, no dispersion correction |
| Thermostat | V-rescale, 298 K, τ = 1.0 ps |
| Barostat | C-rescale, isotropic, 1 bar, τ = 5.0 ps |
| Coordinate saving | every 10 ps (whole system) |

> [!NOTE]
> The `.mdp` files under [`lysozyme/inputs/`](lysozyme/inputs/) and [`lcc_sample/inputs/`](lcc_sample/inputs/) are identical apart from the `title` comment lines, so lysozyme and LCC are simulated under exactly the same protocol.

Stages executed by `run.sh`:

| Stage | Parameter file | Length | Notes |
| --- | --- | --- | --- |
| Ion placement | `ions.mdp` | — | neutralize with Na⁺/Cl⁻ |
| Minimization | `minim.mdp` | ≤ 50 000 steps | steepest descent, Fₘₐₓ < 1000 kJ/mol/nm |
| NVT | `nvt.mdp` | 100 ps | velocities assigned at 298 K, protein restrained |
| NPT | `npt.mdp` | 500 ps | pressure coupling, protein restrained |
| cMD | `cMD_50ns.mdp` | 50 ns | unbiased reference run |
| GaMD equilibration | `gamd_equil.mdp` + `gamd.in` | 1 ns | collects boost parameters (`irest_gamd 0`) |
| GaMD production | `gamd_50ns.mdp` + `gamd_prod.in` | 50 ns | continues from GaMD restart files (`irest_gamd 1`) |

### GaMD parameters

Boost behaviour is controlled by [`lysozyme/inputs/gamd.in`](lysozyme/inputs/gamd.in) and [`lysozyme/inputs/gamd_prod.in`](lysozyme/inputs/gamd_prod.in):

| Parameter | Equilibration | Production | Meaning |
| --- | --- | --- | --- |
| `igamd` | 3 | 3 | dual boost: total potential + dihedrals |
| `iE` / `iEP` / `iED` | 1 | 1 | write energy terms needed for reweighting |
| `ntcmdprep` / `ntcmd` | 50000 / 150000 | — | canonical MD sampling before boost is applied |
| `ntebprep` / `nteb` | 50000 / 200000 | — | boost energy spreading (equilibration) stage |
| `ntave` | 50000 | — | averaging window for boost parameters |
| `sigma0P` / `sigma0D` | 6.0 | 6.0 | lower bound on the std. dev. of boost potentials (kcal/mol) |
| `reweight_nst` / `para_nst` | 50 | 50 | output frequency for reweighting / parameter updates |
| `irest_gamd` | 0 | 1 | start fresh / continue from `gamd-restart.dat` |

The restart files (`gamd-restart.dat`, `gamd-restart-prev.dat`) generated during equilibration are copied into the production directory by the script, so the boost parameters carry over seamlessly.

## Outputs

Each production stage writes into its own directory to keep cMD and GaMD artifacts separate (under `lysozyme/` or `lcc_sample/`):

```
cMD/        md_50ns.{xtc,cpt,edr,log,gro}   # conventional MD
gamd_1/     gamd.{xtc,cpt,edr,log,gro}      # GaMD equilibration
            gamd-restart*.dat               # boost parameters for continuation
gamd_prod/  gamd_prod.{xtc,cpt,edr,log,gro} # GaMD production
            gamd_prod.energy*               # boost potentials for reweighting
```

The compressed `.xtc` trajectories contain the whole system at 10 ps intervals. For quantitative comparison of free-energy landscapes, reweight the GaMD trajectories using the boost-potential output (e.g. with the [PyReweighting](https://github.com/MiaoLab20/pyreweighting) toolkit).

## Analysis

Each sample folder includes `analyze.sh` and `plot_comparison.py` to compare the completed `cMD/` and `gamd_prod/` trajectories. Set `GROMACS` at the top of `analyze.sh` and run it from inside the sample directory:

```bash
cd lysozyme && ./analyze.sh         # or cd lcc_sample && ./analyze.sh
```

This runs GROMACS PBC correction, backbone RMSD, per-residue C-alpha RMSF, radius of gyration, SASA, intramolecular hydrogen bonds, 2D backbone PCA, and energy extraction, then generates overlaid comparison plots and `summary.csv` under `analysis/plots/`.

## References

- [1AKI — Hen egg-white lysozyme, orthorhombic form, 1.5 Å](https://www.rcsb.org/structure/1AKI)
- [6THT — LCC quintuple variant, PET depolymerase](https://www.rcsb.org/structure/6THT)
- Dual-boost GaMD method: Pang, Y.; Miao, Y.; Wang, Y.; McCammon, J. A. [_Gaussian Accelerated Molecular Dynamics in NAMD_](https://doi.org/10.1021/acs.jctc.6b00931). J. Chem. Theory Comput. **2017**, 13, 9–19.
- LCC structure and engineering: Tournier, V.; Topham, C. M.; Gilles, A.; et al. [_An engineered PET depolymerase to break down and recycle plastic bottles_](https://doi.org/10.1038/s41586-020-2149-4). Nature **2020**, 580, 216–219.
- [GROMACS documentation](https://manual.gromacs.org/)
