#!/usr/bin/env bash
# =============================================================================
# Build script for Specy skills
#
# Assembles SKILL.md files from src/skills/ templates by resolving include markers:
#   <!-- include: path -->           → inlines file content as-is
#   <!-- include-code: lang path --> → wraps content in a fenced code block
#
# Also copies conditional runtime files (heuristics, grammars) to dist/.
#
# Usage: ./src/skills/build.sh [skill...]
#   With no arguments, builds all skills.
#   With arguments, builds only the named skills (e.g. distill dialogue).
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
DIST_DIR="$REPO_ROOT/dist"

# The grammars, metamodels, JSON Schemas and examples live in the sibling metamodels repo
# (https://github.com/specy-ai/metamodels), checked out next to this one; SPECY_METAMODELS
# overrides its location. The build copies from there into each skill, so dist/ stays self-contained.
# From a git worktree (e.g. .claude/worktrees/<name>), "next to this one" means next to the main
# checkout, found through the git common dir.
if [[ -n "${SPECY_METAMODELS:-}" ]]; then
  METAMODELS_CANDIDATES=("$SPECY_METAMODELS")
else
  METAMODELS_CANDIDATES=("$REPO_ROOT/../metamodels")
  if GIT_COMMON_DIR="$(git -C "$REPO_ROOT" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)"; then
    MAIN_CHECKOUT="$(dirname "$GIT_COMMON_DIR")"
    [[ "$MAIN_CHECKOUT" != "$REPO_ROOT" ]] && METAMODELS_CANDIDATES+=("$MAIN_CHECKOUT/../metamodels")
  fi
fi
METAMODELS_DIR=""
for candidate in "${METAMODELS_CANDIDATES[@]}"; do
  if [[ -d "$candidate/src/metamodels" ]]; then
    METAMODELS_DIR="$(cd "$candidate" && pwd)"
    break
  fi
done
if [[ -z "$METAMODELS_DIR" ]]; then
  echo "ERROR: metamodels checkout not found; looked in:" >&2
  printf '         %s\n' "${METAMODELS_CANDIDATES[@]}" >&2
  echo "       clone https://github.com/specy-ai/metamodels next to this repo, or set SPECY_METAMODELS" >&2
  exit 1
fi

HEADER="<!-- GENERATED FILE — DO NOT EDIT. Source: src/skills/%s/main.md — Run src/skills/build.sh to regenerate. -->"

# -----------------------------------------------------------------------------
# resolve_includes: reads a template and replaces include markers
# $1 = template file path
# $2 = base directory for resolving relative paths
# -----------------------------------------------------------------------------
resolve_includes() {
  local template="$1"
  local basedir="$2"

  while IFS= read -r line; do
    # <!-- include: path -->
    if [[ "$line" =~ ^'<!-- include: '(.+)' -->'$ ]]; then
      local path="${BASH_REMATCH[1]}"
      local resolved="$basedir/$path"
      if [[ ! -f "$resolved" ]]; then
        # Try from src/skills/ root
        resolved="$SCRIPT_DIR/$path"
      fi
      if [[ -f "$resolved" ]]; then
        cat "$resolved"
      else
        echo "ERROR: include not found: $path (from $template)" >&2
        exit 1
      fi

    # <!-- include-code: lang path -->
    elif [[ "$line" =~ ^'<!-- include-code: '([^ ]+)' '(.+)' -->'$ ]]; then
      local lang="${BASH_REMATCH[1]}"
      local path="${BASH_REMATCH[2]}"
      local resolved="$basedir/$path"
      if [[ ! -f "$resolved" ]]; then
        resolved="$SCRIPT_DIR/$path"
      fi
      if [[ -f "$resolved" ]]; then
        echo '```'"$lang"
        cat "$resolved"
        echo '```'
      else
        echo "ERROR: include-code not found: $path (from $template)" >&2
        exit 1
      fi

    else
      echo "$line"
    fi
  done < "$template"
}

# -----------------------------------------------------------------------------
# build_skill: builds one SKILL.md from its main.md template
# $1 = skill name (distill, dialogue, spec, prd, sysreq, domain)
# -----------------------------------------------------------------------------
build_skill() {
  local skill="$1"
  local src_dir="$SCRIPT_DIR/$skill"
  local out_dir="$DIST_DIR/skills/$skill"
  local template="$src_dir/main.md"
  local output="$out_dir/SKILL.md"

  if [[ ! -f "$template" ]]; then
    echo "SKIP: $template not found" >&2
    return
  fi

  mkdir -p "$out_dir"

  {
    resolve_includes "$template" "$src_dir" | grep -v '^<!-- TEMPLATE' | sed '/./,$!d'
  } > "$output"

  local lines
  lines=$(wc -l < "$output" | tr -d ' ')
  echo "  $skill/SKILL.md: $lines lines"
}

# -----------------------------------------------------------------------------
# copy_runtime_files: copies files needed at runtime (conditional loading)
# These are files the agent reads on demand during execution, not embedded in SKILL.md.
# -----------------------------------------------------------------------------
copy_runtime_files() {
  local SKILLS_OUT="$DIST_DIR/skills"

  # domain-extract-from-code: stack-specific heuristics + domain grammar
  local dxc_heuristics="$SKILLS_OUT/domain-extract-from-code/heuristics"
  mkdir -p "$dxc_heuristics"
  for f in java-spring.md typescript-nestjs.md clojure.md codegraph.md codegraph-workspace.md codegraph-lowered.md; do
    cp "$SCRIPT_DIR/domain-extract-from-code/heuristics/$f" "$dxc_heuristics/$f"
  done
  local dxc_grammars="$SKILLS_OUT/domain-extract-from-code/grammars"
  mkdir -p "$dxc_grammars"
  cp "$METAMODELS_DIR/src/grammars/domain.ebnf" "$dxc_grammars/domain.ebnf"
  echo "  domain-extract-from-code/: 6 heuristics + 1 grammar copied"

  # domain-build-code: stack-specific heuristics + domain grammar + metamodel
  local dbc_heuristics="$SKILLS_OUT/domain-build-code/heuristics"
  mkdir -p "$dbc_heuristics"
  for f in java-spring.md typescript-nestjs.md clojure.md; do
    cp "$SCRIPT_DIR/domain-build-code/heuristics/$f" "$dbc_heuristics/$f"
  done
  local dbc_grammar="$SKILLS_OUT/domain-build-code/grammar"
  local dbc_refs="$SKILLS_OUT/domain-build-code/references"
  mkdir -p "$dbc_grammar" "$dbc_refs"
  cp "$METAMODELS_DIR/src/grammars/domain.ebnf" "$dbc_grammar/domain.ebnf"
  cp "$METAMODELS_DIR/src/metamodels/DOMAIN-METAMODEL.md" "$dbc_refs/DOMAIN-METAMODEL.md"
  echo "  domain-build-code/: 3 heuristics + 1 grammar + 1 reference copied"

  # domain-refactor: domain grammar + metamodel (emits a redesigned .domain)
  local dr_grammar="$SKILLS_OUT/domain-refactor/grammar"
  local dr_refs="$SKILLS_OUT/domain-refactor/references"
  mkdir -p "$dr_grammar" "$dr_refs"
  cp "$METAMODELS_DIR/src/grammars/domain.ebnf" "$dr_grammar/domain.ebnf"
  cp "$METAMODELS_DIR/src/metamodels/DOMAIN-METAMODEL.md" "$dr_refs/DOMAIN-METAMODEL.md"
  echo "  domain-refactor/: 1 grammar + 1 reference copied"

  # sysreq-extract-from-code: sysreq grammar + metamodel reference
  local sxc_heuristics="$SKILLS_OUT/sysreq-extract-from-code/heuristics"
  mkdir -p "$sxc_heuristics"
  cp "$SCRIPT_DIR/sysreq-extract-from-code/heuristics/codegraph.md" "$sxc_heuristics/codegraph.md"
  local sxc_refs="$SKILLS_OUT/sysreq-extract-from-code/references"
  local sxc_grammar="$SKILLS_OUT/sysreq-extract-from-code/grammar"
  mkdir -p "$sxc_refs" "$sxc_grammar"
  cp "$METAMODELS_DIR/src/metamodels/SYSTEM-REQ-METAMODEL.md" "$sxc_refs/SYSTEM-REQ-METAMODEL.md"
  cp "$METAMODELS_DIR/src/grammars/sysreq.ebnf" "$sxc_grammar/sysreq.ebnf"
  echo "  sysreq-extract-from-code/: 1 heuristic + 1 reference + 1 grammar copied"

  # prd-design: grammar + references
  local prd_grammar="$SKILLS_OUT/prd-design/grammar"
  local prd_refs="$SKILLS_OUT/prd-design/references"
  mkdir -p "$prd_grammar" "$prd_refs"
  cp "$METAMODELS_DIR/src/grammars/prd.ebnf" "$prd_grammar/prd.ebnf"
  cp "$METAMODELS_DIR/src/metamodels/PRODUCT-REQ-METAMODEL.md" "$prd_refs/PRODUCT-REQ-METAMODEL.md"
  echo "  prd-design/: 1 grammar + 1 reference copied"

  # sysreq-design: grammar + references
  local sysreq_grammar="$SKILLS_OUT/sysreq-design/grammar"
  local sysreq_refs="$SKILLS_OUT/sysreq-design/references"
  mkdir -p "$sysreq_grammar" "$sysreq_refs"
  cp "$METAMODELS_DIR/src/grammars/sysreq.ebnf" "$sysreq_grammar/sysreq.ebnf"
  cp "$METAMODELS_DIR/src/metamodels/SYSTEM-REQ-METAMODEL.md" "$sysreq_refs/SYSTEM-REQ-METAMODEL.md"
  cp "$METAMODELS_DIR/src/metamodels/PRODUCT-REQ-METAMODEL.md" "$sysreq_refs/PRODUCT-REQ-METAMODEL.md"
  echo "  sysreq-design/: 1 grammar + 2 references copied"

  # domain-design: grammar + references
  local domain_grammar="$SKILLS_OUT/domain-design/grammar"
  local domain_refs="$SKILLS_OUT/domain-design/references"
  mkdir -p "$domain_grammar" "$domain_refs"
  cp "$METAMODELS_DIR/src/grammars/domain.ebnf" "$domain_grammar/domain.ebnf"
  cp "$METAMODELS_DIR/src/metamodels/DOMAIN-METAMODEL.md" "$domain_refs/DOMAIN-METAMODEL.md"
  cp "$METAMODELS_DIR/src/metamodels/SYSTEM-REQ-METAMODEL.md" "$domain_refs/SYSTEM-REQ-METAMODEL.md"
  cp "$METAMODELS_DIR/src/metamodels/PRODUCT-REQ-METAMODEL.md" "$domain_refs/PRODUCT-REQ-METAMODEL.md"
  echo "  domain-design/: 1 grammar + 3 references copied"

  # architecture-design: grammar + references (arch metamodel + domain/sysreq for cross-links)
  local archd_grammar="$SKILLS_OUT/architecture-design/grammar"
  local archd_refs="$SKILLS_OUT/architecture-design/references"
  mkdir -p "$archd_grammar" "$archd_refs"
  cp "$METAMODELS_DIR/src/grammars/architecture.ebnf" "$archd_grammar/architecture.ebnf"
  cp "$METAMODELS_DIR/src/metamodels/SOFTWARE-ARCHITECTURE-METAMODEL.md" "$archd_refs/SOFTWARE-ARCHITECTURE-METAMODEL.md"
  cp "$METAMODELS_DIR/src/metamodels/DOMAIN-METAMODEL.md" "$archd_refs/DOMAIN-METAMODEL.md"
  cp "$METAMODELS_DIR/src/metamodels/SYSTEM-REQ-METAMODEL.md" "$archd_refs/SYSTEM-REQ-METAMODEL.md"
  echo "  architecture-design/: 1 grammar + 3 references copied"

  # architecture-extract-from-code: stack heuristics + arch grammar + metamodel
  local axc_heuristics="$SKILLS_OUT/architecture-extract-from-code/heuristics"
  mkdir -p "$axc_heuristics"
  for f in java-spring.md typescript-nestjs.md clojure.md codegraph.md; do
    cp "$SCRIPT_DIR/architecture-extract-from-code/heuristics/$f" "$axc_heuristics/$f"
  done
  local axc_grammars="$SKILLS_OUT/architecture-extract-from-code/grammars"
  local axc_refs="$SKILLS_OUT/architecture-extract-from-code/references"
  mkdir -p "$axc_grammars" "$axc_refs"
  cp "$METAMODELS_DIR/src/grammars/architecture.ebnf" "$axc_grammars/architecture.ebnf"
  cp "$METAMODELS_DIR/src/metamodels/SOFTWARE-ARCHITECTURE-METAMODEL.md" "$axc_refs/SOFTWARE-ARCHITECTURE-METAMODEL.md"
  echo "  architecture-extract-from-code/: 4 heuristics + 1 grammar + 1 reference copied"

  # architecture-build-code: stack heuristics + arch grammar + metamodel
  local abc_heuristics="$SKILLS_OUT/architecture-build-code/heuristics"
  mkdir -p "$abc_heuristics"
  for f in java-spring.md typescript-nestjs.md clojure.md; do
    cp "$SCRIPT_DIR/architecture-build-code/heuristics/$f" "$abc_heuristics/$f"
  done
  local abc_grammar="$SKILLS_OUT/architecture-build-code/grammar"
  local abc_refs="$SKILLS_OUT/architecture-build-code/references"
  mkdir -p "$abc_grammar" "$abc_refs"
  cp "$METAMODELS_DIR/src/grammars/architecture.ebnf" "$abc_grammar/architecture.ebnf"
  cp "$METAMODELS_DIR/src/metamodels/SOFTWARE-ARCHITECTURE-METAMODEL.md" "$abc_refs/SOFTWARE-ARCHITECTURE-METAMODEL.md"
  echo "  architecture-build-code/: 3 heuristics + 1 grammar + 1 reference copied"

  # synth-design: synth grammar + metamodels + scenario schema + a sound example pair
  local sd_grammar="$SKILLS_OUT/synth-design/grammar"
  local sd_refs="$SKILLS_OUT/synth-design/references"
  local sd_examples="$SKILLS_OUT/synth-design/examples"
  mkdir -p "$sd_grammar" "$sd_refs" "$sd_examples"
  cp "$METAMODELS_DIR/src/grammars/synth.ebnf" "$sd_grammar/synth.ebnf"
  cp "$METAMODELS_DIR/src/metamodels/SYNTH-METAMODEL.md" "$sd_refs/SYNTH-METAMODEL.md"
  cp "$METAMODELS_DIR/src/metamodels/DOMAIN-METAMODEL.md" "$sd_refs/DOMAIN-METAMODEL.md"
  cp "$METAMODELS_DIR/src/schemas/synth-scenario.schema.json" "$sd_refs/synth-scenario.schema.json"
  cp "$METAMODELS_DIR/examples/ecommerce/v2/orders.domain" "$sd_examples/orders.domain"
  cp "$METAMODELS_DIR/examples/ecommerce/v2/orders.synth" "$sd_examples/orders.synth"
  cp "$METAMODELS_DIR/examples/ecommerce/v2/catalogue.synth" "$sd_examples/catalogue.synth"
  cp "$METAMODELS_DIR/examples/ecommerce/v2/catalogue.csv" "$sd_examples/catalogue.csv"
  echo "  synth-design/: 1 grammar + 3 references + 4 examples copied"

  # domain-build-fixtures: stack heuristics + synth metamodel
  local dbf_heuristics="$SKILLS_OUT/domain-build-fixtures/heuristics"
  local dbf_refs="$SKILLS_OUT/domain-build-fixtures/references"
  mkdir -p "$dbf_heuristics" "$dbf_refs"
  for f in dbt.md java-spring.md typescript-nestjs.md clojure.md; do
    cp "$SCRIPT_DIR/domain-build-fixtures/heuristics/$f" "$dbf_heuristics/$f"
  done
  cp "$METAMODELS_DIR/src/metamodels/SYNTH-METAMODEL.md" "$dbf_refs/SYNTH-METAMODEL.md"
  echo "  domain-build-fixtures/: 4 heuristics + 1 reference copied"

  # domain-stubs: the worked example (proposals, stubs and report for the orders model)
  local ds_example="$SKILLS_OUT/domain-stubs/example"
  rm -rf "$ds_example"
  mkdir -p "$ds_example"
  cp -R "$SCRIPT_DIR/domain-stubs/example/." "$ds_example/"
  echo "  domain-stubs/: worked example copied"

  # model-formats: the format contract + the JSON Schemas of the five documents
  local mf_refs="$SKILLS_OUT/model-formats/references"
  local mf_schemas="$mf_refs/schemas"
  mkdir -p "$mf_schemas"
  cp "$METAMODELS_DIR/src/metamodels/MODEL-FORMATS.md" "$mf_refs/MODEL-FORMATS.md"
  for f in domain-model prd sysreq architecture synth-scenario; do
    cp "$METAMODELS_DIR/src/schemas/$f.schema.json" "$mf_schemas/$f.schema.json"
  done
  echo "  model-formats/: 1 reference + 5 schemas copied"
}

# -----------------------------------------------------------------------------
# copy_plugin_manifest: writes the Claude Code plugin manifest into dist/
# so dist/ is a self-contained `specy` plugin (dist/.claude-plugin/plugin.json).
# -----------------------------------------------------------------------------
copy_plugin_manifest() {
  local manifest_dir="$DIST_DIR/.claude-plugin"
  mkdir -p "$manifest_dir"
  cp "$SCRIPT_DIR/plugin/plugin.json" "$manifest_dir/plugin.json"
  echo "  .claude-plugin/plugin.json copied"
}

# -----------------------------------------------------------------------------
# main
# -----------------------------------------------------------------------------
echo "Building skills → $DIST_DIR"

if [[ $# -gt 0 ]]; then
  for skill in "$@"; do
    build_skill "$skill"
  done
else
  # Core skills (artefact-oriented names; invoked as specy:<name>)
  build_skill prd-design
  build_skill sysreq-design
  build_skill sysreq-extract-from-code
  build_skill domain-design
  build_skill domain-build-code
  build_skill domain-extract-from-code
  build_skill domain-refactor
  build_skill architecture-design
  build_skill architecture-extract-from-code
  build_skill architecture-build-code
  # Synthetic data (synthy)
  build_skill synth-design
  build_skill domain-build-fixtures
  # Running a model (synthy's interpreter): proposals and stubs for what the model does not express
  build_skill domain-stubs
  # Auxiliary skills
  build_skill domain-dialogue
  build_skill model-formats
fi

copy_runtime_files
copy_plugin_manifest

echo "Done."
