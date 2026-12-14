#!/usr/bin/env node
import fs from "node:fs";
import path from "node:path";
import process from "node:process";

export const CONTROL_IDS = new Set([
  "lifecycle.discovery",
  "lifecycle.specification",
  "lifecycle.prototype",
  "lifecycle.engineering-plan",
  "lifecycle.verification",
  "lifecycle.release-readiness",
  "risk.security-review",
  "risk.data-migration-plan",
  "risk.privacy-review",
  "governance.agent-instructions",
  "governance.review-policy",
  "governance.release-controls"
]);

const DATE_RE = /^\d{4}-\d{2}-\d{2}$/;

function isDate(value) {
  if (typeof value !== "string" || !DATE_RE.test(value)) return false;
  const date = new Date(`${value}T00:00:00.000Z`);
  return !Number.isNaN(date.valueOf()) && date.toISOString().slice(0, 10) === value;
}

function insideRoot(root, relativePath) {
  if (typeof relativePath !== "string" || relativePath.length === 0 || path.isAbsolute(relativePath)) return false;
  const resolved = path.resolve(root, relativePath);
  return resolved !== root && resolved.startsWith(root + path.sep);
}

export function validateProfile(profile, root, today = new Date().toISOString().slice(0, 10)) {
  const errors = [];
  const warnings = [];
  const controls = Array.isArray(profile?.controls) ? profile.controls : [];
  const exceptions = Array.isArray(profile?.exceptions) ? profile.exceptions : [];
  const exceptionMap = new Map(exceptions.map((item) => [item?.id, item]));
  const seen = new Set();
  let satisfiedRequired = 0;

  if (!profile || profile.schemaVersion !== 1) errors.push("schemaVersion must equal 1.");
  if (!/^\d+\.\d+\.\d+$/.test(profile?.standardVersion ?? "")) errors.push("standardVersion must be semantic version X.Y.Z.");
  const project = profile?.project;
  if (!project || !/^[a-z0-9][a-z0-9-]{1,49}$/.test(project.id ?? "")) errors.push("project.id must be a lowercase slug (2–50 characters).");
  if (!project || !/^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/.test(project.repository ?? "")) errors.push("project.repository must use owner/repository format.");
  if (!project || !["application", "service", "library", "governance", "infrastructure"].includes(project.type)) errors.push("project.type is invalid.");
  if (!project || !["low", "standard", "high"].includes(project.riskTier)) errors.push("project.riskTier must be low, standard or high.");
  if (!project?.owner || !project?.name) errors.push("project.name and project.owner are required.");

  for (const control of controls) {
    const id = control?.id;
    if (!id || !CONTROL_IDS.has(id)) {
      errors.push(`Unknown or missing control ID: ${id ?? "(missing)"}.`);
      continue;
    }
    if (seen.has(id)) errors.push(`Duplicate control ID: ${id}.`);
    seen.add(id);

    if (control.disposition === "required") {
      if (!control.artifact) errors.push(`${id}: required control must declare an artifact path.`);
      else if (!insideRoot(root, control.artifact)) errors.push(`${id}: artifact path must be a safe repository-relative path: ${control.artifact}`);
      else {
        try {
          const realRoot = fs.realpathSync(root);
          const realArtifact = fs.realpathSync(path.resolve(root, control.artifact));
          if (!realArtifact.startsWith(realRoot + path.sep) || !fs.statSync(realArtifact).isFile()) {
            errors.push(`${id}: artifact must resolve to a regular file inside the repository: ${control.artifact}`);
          } else {
            satisfiedRequired += 1;
          }
        } catch {
          errors.push(`${id}: required artifact is missing: ${control.artifact}`);
        }
      }
    } else if (control.disposition === "not-applicable") {
      if ((control.reason ?? "").trim().length < 10) errors.push(`${id}: not-applicable requires a reason of at least 10 characters.`);
      warnings.push(`${id}: marked not-applicable; human review is still required.`);
    } else if (control.disposition === "exception") {
      const exception = exceptionMap.get(control.exceptionId);
      if (!exception) errors.push(`${id}: referenced exception ${control.exceptionId ?? "(missing)"} does not exist.`);
      else if (exception.controlId !== id) errors.push(`${id}: exception controlId does not match.`);
    } else {
      errors.push(`${id}: disposition must be required, not-applicable or exception.`);
    }
  }

  if (controls.length === 0) errors.push("At least one control must be declared.");

  for (const exception of exceptions) {
    for (const field of ["id", "controlId", "scope", "rationale", "approvedBy", "decisionRef"]) {
      if (typeof exception?.[field] !== "string" || exception[field].trim().length < 2) errors.push(`Exception has missing/invalid ${field}.`);
    }
    if (!isDate(exception?.approvedOn) || !isDate(exception?.expiresOn)) errors.push(`Exception ${exception?.id ?? "(unknown)"} must use valid YYYY-MM-DD dates.`);
    else {
      if (exception.approvedOn > today) errors.push(`Exception ${exception.id} approval date is in the future.`);
      if (exception.expiresOn < today) errors.push(`Exception ${exception.id} expired on ${exception.expiresOn}.`);
      if (exception.expiresOn < exception.approvedOn) errors.push(`Exception ${exception.id} expires before approval.`);
    }
  }

  const required = controls.filter((c) => c.disposition === "required").length;

  return {
    valid: errors.length === 0,
    projectId: project?.id ?? null,
    riskTier: project?.riskTier ?? null,
    declaredControls: controls.length,
    requiredControls: required,
    structuralSatisfaction: required === 0 ? null : Math.round((satisfiedRequired / required) * 100),
    errors,
    warnings
  };
}

function main() {
  const args = process.argv.slice(2);
  const getArg = (name, fallback) => {
    const index = args.indexOf(name);
    return index >= 0 ? args[index + 1] : fallback;
  };
  const root = path.resolve(getArg("--root", process.cwd()));
  const manifestPath = getArg("--manifest", ".palma/paes.json");
  const fullPath = path.resolve(root, manifestPath);
  if (!insideRoot(root, manifestPath) || !fs.existsSync(fullPath)) {
    console.error(`PAES profile not found or path is outside repository: ${manifestPath}`);
    process.exitCode = 2;
    return;
  }
  let profile;
  try {
    profile = JSON.parse(fs.readFileSync(fullPath, "utf8"));
  } catch (error) {
    console.error(`PAES profile is not valid JSON: ${error.message}`);
    process.exitCode = 2;
    return;
  }
  const report = validateProfile(profile, root);
  console.log(JSON.stringify(report, null, 2));
  if (!report.valid) process.exitCode = 1;
}

if (process.argv[1] && path.resolve(process.argv[1]) === path.resolve(new URL(import.meta.url).pathname)) main();
