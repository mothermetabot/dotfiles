#!/usr/bin/env bash
# atuin setup, run by both bootstraps after the package install. Safe to re-run.
# bootstrap.ps1 does not run this file through bash: it executes every line
# that starts with `atuin ` itself, so keep each command on one line.
set -euo pipefail

atuin setup --only --daemon
# Rank by how often a command was run, far more than by how recently.
atuin config set search.frequency_score_multiplier 10.0
atuin config set search.recency_score_multiplier 0.1
