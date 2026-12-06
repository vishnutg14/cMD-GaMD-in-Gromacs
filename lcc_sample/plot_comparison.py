#!/usr/bin/env python3
"""Compare cMD and GaMD GROMACS .xvg outputs with plots and summary stats."""

import argparse
import csv
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np


def load_xvg(path):
    """Read numeric columns from a GROMACS .xvg file."""
    rows = []
    with open(path, "r") as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith("#") or line.startswith("@"):
                continue
            rows.append([float(x) for x in line.split()])
    return np.array(rows)


def plot_pair(x_cmd, y_cmd, x_gamd, y_gamd, xlabel, ylabel, title, out_file):
    """Plot cMD vs GaMD on the same axes."""
    plt.figure(figsize=(8, 4.5), dpi=150)
    plt.plot(x_cmd, y_cmd, label="cMD", color="tab:blue", linewidth=1.2)
    plt.plot(x_gamd, y_gamd, label="GaMD", color="tab:red", linewidth=1.2)
    plt.xlabel(xlabel)
    plt.ylabel(ylabel)
    plt.title(title)
    plt.legend()
    plt.grid(alpha=0.25, linestyle="--")
    plt.tight_layout()
    plt.savefig(out_file)
    plt.close()


parser = argparse.ArgumentParser(description="Compare cMD and GaMD analyses.")
parser.add_argument("--cmd-dir", default="analysis/cMD")
parser.add_argument("--gamd-dir", default="analysis/gamd")
parser.add_argument("--out-dir", default="analysis/plots")
args = parser.parse_args()

cmd_dir = Path(args.cmd_dir)
gamd_dir = Path(args.gamd_dir)
out_dir = Path(args.out_dir)
out_dir.mkdir(parents=True, exist_ok=True)

# Metrics to compare: (file, x_scale, xlabel, ylabel, title, output_png)
metrics = [
    (
        "rmsd_backbone.xvg",
        1.0,
        "Time (ns)",
        "Backbone RMSD (nm)",
        "Backbone RMSD: cMD vs GaMD",
        "rmsd_comparison.png",
    ),
    (
        "rmsf_ca.xvg",
        1.0,
        "Residue",
        "C-alpha RMSF (nm)",
        "Per-Residue RMSF: cMD vs GaMD",
        "rmsf_comparison.png",
    ),
    (
        "gyrate.xvg",
        0.001,
        "Time (ns)",
        "Radius of Gyration (nm)",
        "Radius of Gyration: cMD vs GaMD",
        "gyrate_comparison.png",
    ),
    (
        "sasa.xvg",
        1.0,
        "Time (ns)",
        "SASA (nm^2)",
        "SASA: cMD vs GaMD",
        "sasa_comparison.png",
    ),
    (
        "hbond.xvg",
        1.0,
        "Time (ns)",
        "Hydrogen Bonds",
        "Protein H-Bonds: cMD vs GaMD",
        "hbond_comparison.png",
    ),
]

summary = []

for fname, x_scale, xlabel, ylabel, title, png_name in metrics:
    cmd_file = cmd_dir / fname
    gamd_file = gamd_dir / fname
    if not cmd_file.exists() or not gamd_file.exists():
        print(f"Skipping {fname} (file not found)")
        continue

    cmd_data = load_xvg(cmd_file)
    gamd_data = load_xvg(gamd_file)

    plot_pair(
        cmd_data[:, 0] * x_scale,
        cmd_data[:, 1],
        gamd_data[:, 0] * x_scale,
        gamd_data[:, 1],
        xlabel,
        ylabel,
        title,
        out_dir / png_name,
    )

    for name, values in [("cMD", cmd_data[:, 1]), ("GaMD", gamd_data[:, 1])]:
        summary.append(
            {
                "metric": ylabel,
                "simulation": name,
                "mean": float(np.mean(values)),
                "std": float(np.std(values, ddof=1)),
                "min": float(np.min(values)),
                "median": float(np.median(values)),
                "max": float(np.max(values)),
            }
        )

# 2D PCA scatter plot
cmd_pca_file = cmd_dir / "pca_2d.xvg"
gamd_pca_file = gamd_dir / "pca_2d.xvg"
if cmd_pca_file.exists() and gamd_pca_file.exists():
    cmd_pca = load_xvg(cmd_pca_file)
    gamd_pca = load_xvg(gamd_pca_file)

    plt.figure(figsize=(6.5, 5.5), dpi=150)
    plt.scatter(
        cmd_pca[:, 0], cmd_pca[:, 1], s=6, alpha=0.35, color="tab:blue", label="cMD"
    )
    plt.scatter(
        gamd_pca[:, 0], gamd_pca[:, 1], s=6, alpha=0.35, color="tab:red", label="GaMD"
    )
    plt.xlabel("PC1 (nm)")
    plt.ylabel("PC2 (nm)")
    plt.title("2D PCA Projection (Backbone)")
    plt.legend()
    plt.grid(alpha=0.25, linestyle="--")
    plt.tight_layout()
    plt.savefig(out_dir / "pca_2d_comparison.png")
    plt.close()

# Save summary CSV
if summary:
    csv_path = out_dir / "summary.csv"
    with open(csv_path, "w", newline="") as f:
        writer = csv.DictWriter(
            f,
            fieldnames=["metric", "simulation", "mean", "std", "min", "median", "max"],
        )
        writer.writeheader()
        writer.writerows(summary)

    print(f"Saved summary to {csv_path}")
    for row in summary:
        print(
            f"{row['metric']:25s} | {row['simulation']:4s} | mean={row['mean']:.4f} +/- {row['std']:.4f}"
        )
