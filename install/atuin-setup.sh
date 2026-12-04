#!/usr/bin/env bash
# One-time atuin setup. Run after the bootstrap has installed atuin:
#   bash install/atuin-setup.sh      (Git Bash on Windows)
set -euo pipefail

atuin setup --only --daemon
# Rank by how often a command was run, far more than by how recently.
atuin config set search.frequency_score_multiplier 10.0
atuin config set search.recency_score_multiplier 0.1
