---
name: quartus-build
description: Run configured Quartus synthesis, fitting or timing checks and evaluate measured FPGA resource optimizations without changing contracted processor behavior.
---

# Quartus build and resource evidence

Read the [project profile](../../project-config/PROJECT_CONFIG.md), machine-local executable configuration and relevant architecture/interface contracts. Use the selected version/device/top/variant rather than hardcoded defaults in this skill. A recorded executable path is not evidence of a working project or license checkout.

## Establish a reproducible build

Validate executables and project prerequisites. Record source/configuration identity, actual tool version, device, top, generics/features, compiler/fitter settings, seed and constraints. Resolve source/project paths from their configured bases and verify that the build includes the intended source list. Keep source configuration separate from generated outputs and never hand-edit reports/caches as an optimization.

For absent target/constraints or incomplete HDL, identify the particular check that cannot yet run; do not claim fit/timing success or select a different device silently. An exploratory synthesis-only result must be labeled with its actual limited configuration.

## Interpret evidence

Distinguish analysis/synthesis estimates, fitted resources, assembly/programming output and timing analysis. Inspect warnings in context, inferred latch/storage behavior, intended memory dimensions/ports/latency, initialization and physical RAM mapping. Non-zero block memory alone does not prove the intended memory was fully inferred.

Assess clocks, constraints, unconstrained paths and timing failures before claiming closure. Record resource and timing effects together. A completed fit is not a passed functional test; power-up/programming success is not evidence that runtime reset or hazards work.

## Optimize within the contract

Start from a named functional baseline. Compare candidate results under controlled tool/device/variant/settings/constraints; isolate changes enough to attribute effects. Investigate actual duplicated/dead/over-wide hardware and failed inference rather than promising a fixed ALM saving from source syntax.

Preserve meaningful state, validity/response information, state-update priority and observable latency. A change to those contracts is an architecture proposal, not a transparent optimization. Run affected functional regressions after edits and remeasure relevant physical results. Resource variation across builds is not proof of a semantic improvement.

Deliver commands/configuration, warnings, memory evidence, before/after area and timing, functional regression results and missing checks. Label preliminary estimates and environmental/tool failures distinctly.

## Project application

Current selected Quartus is Lite 20.1.1 Build 720, target 5CSEMA5F31C6, static DYNAMIC_PREDICT=false first. Course 16.1 provenance is separate. Inspect complete 4096x32 mapping and actual fit/timing; document estimates are not measurements.
