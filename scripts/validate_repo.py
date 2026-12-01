#!/usr/bin/env python3
"""Static and cross-artifact validator for the Company Brain Starter Repository.

Validates:
  1. JSON files (.json, .json.example)
  2. Multi-document YAML configs (mcp/*.yaml, knowledge_catalog/*.yaml)
  3. SQL @param parity vs. MCP tool parameters and ${ENV_VAR} parity vs. Cloud Run env
  4. Terraform (.tf) brace/quote balance and var.<name> declaration parity
  5. LookML (.lkml) brace balance, ;; termination, primary_key, join relationship,
     and fail-closed sql_always_where enforcement
  6. BigQuery SQL (.sql) syntax sanity and shared ACL table parity
  7. Security & external-distribution hygiene scan (no internal links or secrets)
"""

from __future__ import annotations

import json
import pathlib
import re
import sys
from typing import Any

try:
  import yaml  # type: ignore
except ImportError:
  yaml = None


REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent


class ValidationReport:
  def __init__(self) -> None:
    self.errors: list[str] = []
    self.warnings: list[str] = []
    self.checks: int = 0

  def ok(self) -> None:
    self.checks += 1

  def error(self, msg: str) -> None:
    self.errors.append(msg)

  def warn(self, msg: str) -> None:
    self.warnings.append(msg)


def rel(path: pathlib.Path) -> str:
  return str(path.relative_to(REPO_ROOT))


def check_json_files(report: ValidationReport) -> None:
  for path in sorted(REPO_ROOT.rglob("*.json*")):
    if not (path.name.endswith(".json") or path.name.endswith(".json.example")):
      continue
    try:
      json.loads(path.read_text(encoding="utf-8"))
      report.ok()
    except Exception as exc:  # noqa: BLE001
      report.error(f"Invalid JSON in {rel(path)}: {exc}")


def check_mcp_yaml_files(report: ValidationReport) -> set[str]:
  primary_env_vars: set[str] = set()
  if yaml is None:
    report.error("PyYAML is required to validate YAML files cleanly.")
    return primary_env_vars

  for path in sorted((REPO_ROOT / "mcp").glob("*.yaml")):
    raw = path.read_text(encoding="utf-8")
    # Collect ${VAR} or ${VAR:default} placeholders outside comment lines
    non_comment_lines = [
        line for line in raw.splitlines() if not line.lstrip().startswith("#")
    ]
    env_vars = set(
        re.findall(r"\$\{([A-Z0-9_]+)(?::[^}]*)?\}", "\n".join(non_comment_lines))
    )
    if path.name == "tools.yaml":
      primary_env_vars = env_vars

    try:
      docs = [doc for doc in yaml.safe_load_all(raw) if doc is not None]
    except Exception as exc:  # noqa: BLE001
      report.error(f"YAML parse error in {rel(path)}: {exc}")
      continue

    if not docs:
      report.error(f"No YAML documents found in {rel(path)}")
      continue

    auth_services: set[str] = set()
    sources: set[str] = set()
    tools: set[str] = set()

    for idx, doc in enumerate(docs, start=1):
      if not isinstance(doc, dict) or "kind" not in doc or "name" not in doc:
        report.error(f"{rel(path)} doc #{idx} missing required 'kind' or 'name'")
        continue
      kind = doc["kind"]
      name = doc["name"]
      report.ok()

      if kind == "authService":
        auth_services.add(name)
        if doc.get("type") == "generic":
          if not doc.get("authorizationServer") or not doc.get("audience"):
            report.error(
                f"{rel(path)} authService '{name}' requires authorizationServer and audience"
            )
      elif kind == "source":
        sources.add(name)
        if doc.get("type") == "bigquery":
          if doc.get("writeMode") != "blocked":
            report.error(
                f"{rel(path)} BigQuery source '{name}' must set writeMode: blocked"
            )
          if not doc.get("allowedDatasets"):
            report.error(
                f"{rel(path)} BigQuery source '{name}' must scope allowedDatasets"
            )
          if not doc.get("maximumBytesBilled"):
            report.error(
                f"{rel(path)} BigQuery source '{name}' must set maximumBytesBilled"
            )
      elif kind == "tool":
        tools.add(name)
        src = doc.get("source")
        if src not in sources:
          report.error(f"{rel(path)} tool '{name}' references undeclared source '{src}'")
        for req_auth in doc.get("authRequired", []):
          if req_auth not in auth_services:
            report.error(
                f"{rel(path)} tool '{name}' references undeclared authService '{req_auth}'"
            )
        if doc.get("type") == "bigquery-sql":
          stmt = doc.get("statement", "")
          if not stmt:
            report.error(f"{rel(path)} tool '{name}' missing SQL statement")
            continue
          declared_params: dict[str, dict[str, Any]] = {
              p["name"]: p for p in doc.get("parameters", [])
          }
          # Ensure caller_email and caller_email_verified are authenticated, not LLM-supplied
          caller_param = declared_params.get("caller_email")
          if not caller_param or not caller_param.get("authServices"):
            report.error(
                f"{rel(path)} tool '{name}' must bind caller_email via authServices"
            )
          verified_param = declared_params.get("caller_email_verified")
          if (
              not verified_param
              or not verified_param.get("authServices")
              or verified_param.get("allowedValues") != [True]
          ):
            report.error(
                f"{rel(path)} tool '{name}' must bind caller_email_verified via authServices with allowedValues: [true]"
            )
          annotations = doc.get("annotations") or {}
          if annotations.get("readOnlyHint") is not True:
            report.error(
                f"{rel(path)} tool '{name}' must set annotations.readOnlyHint: true"
            )
          # Strip single-quoted string literals before checking @param references
          sql_no_strings = re.sub(r"'[^']*'", "''", stmt)
          referenced_params = set(re.findall(r"@([a-zA-Z_][a-zA-Z0-9_]*)", sql_no_strings))
          undeclared = referenced_params - set(declared_params)
          unused = set(declared_params) - referenced_params
          if undeclared:
            report.error(
                f"{rel(path)} tool '{name}' references undeclared SQL params: {sorted(undeclared)}"
            )
          if unused:
            report.error(
                f"{rel(path)} tool '{name}' declares unused parameters: {sorted(unused)}"
            )
          if "meeting_acl_principals" not in stmt:
            report.error(
                f"{rel(path)} tool '{name}' must enforce meeting_acl_principals ACLs"
            )
          if "NULLIF(TRIM(@caller_email), '')" not in stmt:
            report.error(
                f"{rel(path)} tool '{name}' must fail closed with NULLIF(TRIM(@caller_email), '')"
            )
      elif kind == "toolset":
        for tool_name in doc.get("tools", []):
          if tool_name not in tools:
            report.error(
                f"{rel(path)} toolset '{name}' references undeclared tool '{tool_name}'"
            )

  # Validate Knowledge Catalog starter YAML too
  for path in sorted((REPO_ROOT / "knowledge_catalog").glob("*.yaml")):
    try:
      data = yaml.safe_load(path.read_text(encoding="utf-8"))
      if not isinstance(data, dict) or "contextSet" not in data or "entries" not in data:
        report.error(f"{rel(path)} missing contextSet or entries keys")
      else:
        report.ok()
    except Exception as exc:  # noqa: BLE001
      report.error(f"YAML parse error in {rel(path)}: {exc}")

  return primary_env_vars


def check_brace_balance(text: str, filename: str, report: ValidationReport) -> None:
  depth = 0
  in_single = False
  in_double = False
  escaped = False
  for line_no, line in enumerate(text.splitlines(), start=1):
    # Skip full-line comments
    stripped = line.lstrip()
    if stripped.startswith("#") or stripped.startswith("//") or stripped.startswith("--"):
      continue
    for ch in line:
      if escaped:
        escaped = False
        continue
      if ch == "\\" and (in_single or in_double):
        escaped = True
        continue
      if ch == "'" and not in_double:
        in_single = not in_single
      elif ch == '"' and not in_single:
        in_double = not in_double
      elif not in_single and not in_double:
        if ch == "{":
          depth += 1
        elif ch == "}":
          depth -= 1
          if depth < 0:
            report.error(f"Unmatched '}}' in {filename}:{line_no}")
            return
  if depth != 0:
    report.error(f"Unbalanced '{{}}' in {filename} (final depth={depth})")
  else:
    report.ok()


def check_terraform_files(report: ValidationReport, primary_env_vars: set[str]) -> None:
  infra_dir = REPO_ROOT / "infra"
  variables_tf = (infra_dir / "variables.tf").read_text(encoding="utf-8")
  declared_vars = set(re.findall(r'variable\s+"([a-zA-Z0-9_]+)"', variables_tf))

  referenced_vars: set[str] = set()
  cloud_run_env_vars: set[str] = set()

  for tf_path in sorted(infra_dir.glob("*.tf")):
    content = tf_path.read_text(encoding="utf-8")
    check_brace_balance(content, rel(tf_path), report)
    referenced_vars.update(re.findall(r"\bvar\.([a-zA-Z0-9_]+)\b", content))
    if tf_path.name == "cloud_run.tf":
      cloud_run_env_vars.update(
          re.findall(r'env\s*\{\s*name\s*=\s*"([A-Z0-9_]+)"', content, re.MULTILINE)
      )
      if "TOOLBOX_URL" not in cloud_run_env_vars:
        report.error("infra/cloud_run.tf must set TOOLBOX_URL env var for mcpEnabled: true")
      if "allUsers" in content:
        report.error("infra/cloud_run.tf must not grant allUsers access by default")

  undeclared_vars = referenced_vars - declared_vars
  if undeclared_vars:
    report.error(f"Terraform references undeclared variables: {sorted(undeclared_vars)}")
  else:
    report.ok()

  missing_env_in_cloud_run = primary_env_vars - cloud_run_env_vars
  if missing_env_in_cloud_run:
    report.error(
        f"mcp/tools.yaml uses env vars not injected in infra/cloud_run.tf: {sorted(missing_env_in_cloud_run)}"
    )
  else:
    report.ok()

  # Verify terraform.tfvars.example keys exist in variables.tf
  tfvars_example = (infra_dir / "terraform.tfvars.example").read_text(encoding="utf-8")
  example_keys = set(
      re.findall(r"^([a-zA-Z0-9_]+)\s*=", tfvars_example, re.MULTILINE)
  )
  unknown_example_keys = example_keys - declared_vars
  if unknown_example_keys:
    report.error(
        f"infra/terraform.tfvars.example sets undeclared vars: {sorted(unknown_example_keys)}"
    )
  else:
    report.ok()


def check_lookml_files(report: ValidationReport) -> None:
  lookml_dir = REPO_ROOT / "lookml"
  views_dir = lookml_dir / "views"
  model_path = lookml_dir / "models" / "company_brain.model.lkml"

  for lkml_path in sorted(lookml_dir.rglob("*.lkml")):
    content = lkml_path.read_text(encoding="utf-8")
    # Strip Liquid {{ ... }} before brace balance check because Liquid uses {{ }}
    no_liquid = re.sub(r"\{\{.*?\}\}", "", content)
    check_brace_balance(no_liquid, rel(lkml_path), report)
    # Verify every sql* / expression block terminates with ;;
    sql_starts = len(
        re.findall(
            r"^\s*(sql|sql_on|sql_always_where|sql_table_name|sql_trigger|expression)\s*:",
            content,
            re.MULTILINE,
        )
    )
    semis = content.count(";;")
    if sql_starts != semis:
      report.error(
          f"{rel(lkml_path)} has {sql_starts} LookML SQL/expression blocks but {semis} ';;' terminators"
      )
    else:
      report.ok()

  # Check every view defines a primary_key: yes and agent_exposed_fields set
  for view_path in sorted(views_dir.glob("*.view.lkml")):
    content = view_path.read_text(encoding="utf-8")
    if not re.search(r"\bprimary_key:\s*yes\b", content):
      report.error(f"{rel(view_path)} missing required 'primary_key: yes'")
    else:
      report.ok()
    if "set: agent_exposed_fields" not in content:
      report.error(f"{rel(view_path)} missing 'set: agent_exposed_fields'")
    else:
      report.ok()

  # Check model Explore governance guarantees
  model_text = model_path.read_text(encoding="utf-8")
  if "sql_always_where:" not in model_text or "meeting_acl_principals" not in model_text:
    report.error(f"{rel(model_path)} missing sql_always_where against meeting_acl_principals")
  else:
    report.ok()
  if "NULLIF(TRIM(" not in model_text:
    report.error(f"{rel(model_path)} sql_always_where must fail closed via NULLIF(TRIM(...))")
  else:
    report.ok()

  # Verify every join declares an explicit relationship
  joins = re.findall(r"join:\s*([a-zA-Z0-9_]+)\s*\{([^}]*)\}", model_text, re.DOTALL)
  if not joins:
    report.error(f"{rel(model_path)} has no joins defined")
  for join_name, body in joins:
    if not re.search(r"\brelationship:\s*(one_to_one|one_to_many|many_to_one|many_to_many)\b", body):
      report.error(f"{rel(model_path)} join '{join_name}' missing explicit relationship:")
    else:
      report.ok()


def check_sql_files(report: ValidationReport) -> None:
  bq_dir = REPO_ROOT / "bigquery"
  for sql_path in sorted(bq_dir.glob("*.sql")):
    content = sql_path.read_text(encoding="utf-8")
    # Remove single-line comments and string literals before paren check
    no_comments = re.sub(r"--[^\n]*", "", content)
    no_strings = re.sub(r"'[^']*'", "''", no_comments)
    depth = 0
    for ch in no_strings:
      if ch == "(":
        depth += 1
      elif ch == ")":
        depth -= 1
        if depth < 0:
          report.error(f"Unmatched ')' in {rel(sql_path)}")
          break
    if depth != 0:
      report.error(f"Unbalanced parentheses in {rel(sql_path)} (depth={depth})")
    else:
      report.ok()

  schema_sql = (bq_dir / "01_schema_and_indexes.sql").read_text(encoding="utf-8")
  for required_table in (
      "meetings",
      "meeting_decisions",
      "meeting_action_items",
      "meeting_acl_principals",
      "meeting_account_map",
      "knowledge_chunks",
      "sfdc_accounts",
      "sfdc_opportunities",
  ):
    if f".{required_table}`" not in schema_sql:
      report.error(f"01_schema_and_indexes.sql missing table '{required_table}'")
    else:
      report.ok()


def check_external_hygiene(report: ValidationReport) -> None:
  forbidden_patterns = [
      (r"\bgo/[a-zA-Z0-9_-]+", "Google internal go/ link"),
      (r"\bb/[0-9]{6,}", "Google internal Buganizer b/ ID"),
      (r"\bcl/[0-9]{6,}", "Google internal Piper cl/ ID"),
      (r"corp\.google\.com", "Google internal corp.google.com hostname"),
      (r"googleplex\.com", "Google internal googleplex.com hostname"),
      (r"AIza[0-9A-Za-z_-]{35}", "Hardcoded Google API key"),
      (r"BEGIN [A-Z ]*PRIVATE KEY", "Hardcoded private key"),
  ]
  for path in sorted(REPO_ROOT.rglob("*")):
    if not path.is_file() or path.name == "validate_repo.py":
      continue
    try:
      text = path.read_text(encoding="utf-8")
    except UnicodeDecodeError:
      continue
    for pattern, label in forbidden_patterns:
      if re.search(pattern, text):
        report.error(f"Forbidden content ({label}) detected in {rel(path)}")
  report.ok()


def main() -> int:
  report = ValidationReport()
  check_json_files(report)
  primary_env_vars = check_mcp_yaml_files(report)
  check_terraform_files(report, primary_env_vars)
  check_lookml_files(report)
  check_sql_files(report)
  check_external_hygiene(report)

  print(f"Ran {report.checks} validation checks across {REPO_ROOT.name}.")
  for warning in report.warnings:
    print(f"WARNING: {warning}")
  if report.errors:
    for err in report.errors:
      print(f"ERROR: {err}", file=sys.stderr)
    print(f"FAILED with {len(report.errors)} error(s).", file=sys.stderr)
    return 1

  print("ALL CHECKS PASSED.")
  return 0


if __name__ == "__main__":
  sys.exit(main())
