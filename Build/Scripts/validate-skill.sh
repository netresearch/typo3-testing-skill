#!/bin/bash
# SPDX-License-Identifier: MIT
# SPDX-FileCopyrightText: Lufox Digital GmbH
# validate-skill.sh - Validate Netresearch skill repository structure
# Usage: ./validate-skill.sh [repo-root-path]
#
# Checks: SKILL.md frontmatter, body size, composer.json, plugin.json,
#          cross-file consistency, required files
# Exit: 0 = valid, 1 = errors found

set -euo pipefail

REPO_DIR="${1:-.}"
ERRORS=0
WARNINGS=0
NAME=""

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

error() { echo -e "${RED}ERROR:${NC} $1"; ((ERRORS++)) || true; }
warning() { echo -e "${YELLOW}WARNING:${NC} $1"; ((WARNINGS++)) || true; }
success() { echo -e "${GREEN}OK:${NC} $1"; }

echo "Validating skill repository: $REPO_DIR"
echo "========================================"

# --- Discover SKILL.md ---
SKILL_FILE=""
if [[ -f "$REPO_DIR/SKILL.md" ]]; then
    SKILL_FILE="$REPO_DIR/SKILL.md"
else
    for f in "$REPO_DIR"/skills/*/SKILL.md; do
        if [[ -f "$f" ]]; then
            SKILL_FILE="$f"
            break
        fi
    done
fi

# --- SKILL.md checks ---
if [[ -n "$SKILL_FILE" ]]; then
    success "SKILL.md found: ${SKILL_FILE#"$REPO_DIR"/}"

    # Frontmatter delimiter
    if head -1 "$SKILL_FILE" | grep -q "^---$"; then
        success "SKILL.md has frontmatter"

        # Extract frontmatter fields (between first two --- lines)
        FRONTMATTER=$(sed -n '2,/^---$/{ /^---$/d; p; }' "$SKILL_FILE")

        # Check only name + description allowed in frontmatter
        EXTRA_FIELDS=$(echo "$FRONTMATTER" | grep -E "^[a-z_-]+:" | grep -vE "^(name|description):" || true)
        if [[ -z "$EXTRA_FIELDS" ]]; then
            success "Frontmatter has only name + description"
        else
            FIELD_NAMES=$(echo "$EXTRA_FIELDS" | sed 's/:.*//' | tr '\n' ', ' | sed 's/,$//')
            error "Frontmatter has disallowed fields: $FIELD_NAMES"
        fi

        # Check name field
        if echo "$FRONTMATTER" | grep -q "^name:"; then
            NAME=$(echo "$FRONTMATTER" | grep "^name:" | head -1 | sed 's/name: *//' | tr -d '"')
            if [[ "$NAME" =~ ^[a-z0-9-]{1,64}$ ]]; then
                success "SKILL.md name valid: $NAME"
            else
                error "SKILL.md name invalid (lowercase, hyphens, max 64): $NAME"
            fi
        else
            error "SKILL.md missing 'name' field"
        fi

        # Check description field and prefix
        if echo "$FRONTMATTER" | grep -q "^description:"; then
            DESC=$(echo "$FRONTMATTER" | grep "^description:" | head -1 | sed 's/description: *//' | sed 's/^"//' | sed 's/"$//')
            if [[ "$DESC" == Use\ when* ]]; then
                success "Description starts with 'Use when'"
            else
                error "Description must start with 'Use when': ${DESC:0:60}..."
            fi
        else
            error "SKILL.md missing 'description' field"
        fi
    else
        error "SKILL.md missing frontmatter (must start with ---)"
    fi

    # Body size: lines after the front matter, as the shared validator in
    # netresearch/skill-repo-skill counts them since 5de586c (the Agent Skills
    # spec recommends a SKILL.md under 500 lines). The former 500-WORD cap on
    # the whole file failed this repository's own SKILL.md, so the pre-commit
    # hook rejected every commit while CI passed.
    BODY_LINES=$(awk 'BEGIN{d=0} /^---$/{d++; next} d>=2{print}' "$SKILL_FILE" | wc -l)
    if [[ $BODY_LINES -gt 500 ]]; then
        error "SKILL.md body is $BODY_LINES lines (spec recommends under 500)"
    elif [[ $BODY_LINES -gt 300 ]]; then
        warning "SKILL.md body is $BODY_LINES lines (past 300, move reference material into references/)"
    else
        success "SKILL.md body is $BODY_LINES lines"
    fi
else
    error "SKILL.md not found (checked root and skills/*/)"
fi

# --- Required files ---
for file in README.md .gitignore; do
    if [[ -f "$REPO_DIR/$file" ]]; then
        success "$file exists"
    else
        error "$file not found"
    fi
done

# License: pass if EITHER a legacy LICENSE file exists OR the split pair
# LICENSE-MIT + LICENSE-CC-BY-SA-4.0 both exist. Both forms coexisting (e.g.
# mid-migration from single to split) is fine — a plain LICENSE alone already
# satisfies the check, so we don't fail just because the split pair is
# incomplete in that case.
_has_legacy="no"; _has_mit="no"; _has_ccbysa="no"
[[ -f "$REPO_DIR/LICENSE" ]] && _has_legacy="yes"
[[ -f "$REPO_DIR/LICENSE-MIT" ]] && _has_mit="yes"
[[ -f "$REPO_DIR/LICENSE-CC-BY-SA-4.0" ]] && _has_ccbysa="yes"

if [[ "$_has_legacy" == "yes" ]]; then
    success "LICENSE exists"
    [[ "$_has_mit" == "yes" ]] && success "LICENSE-MIT also present (split in addition to legacy)"
    [[ "$_has_ccbysa" == "yes" ]] && success "LICENSE-CC-BY-SA-4.0 also present"
elif [[ "$_has_mit" == "yes" && "$_has_ccbysa" == "yes" ]]; then
    success "LICENSE-MIT exists"
    success "LICENSE-CC-BY-SA-4.0 exists"
elif [[ "$_has_mit" == "yes" ]]; then
    error "LICENSE-CC-BY-SA-4.0 not found (required alongside LICENSE-MIT when not using a legacy LICENSE)"
elif [[ "$_has_ccbysa" == "yes" ]]; then
    error "LICENSE-MIT not found (required alongside LICENSE-CC-BY-SA-4.0 when not using a legacy LICENSE)"
else
    error "LICENSE not found (expected LICENSE or split LICENSE-MIT + LICENSE-CC-BY-SA-4.0)"
fi
unset _has_legacy _has_mit _has_ccbysa

# Release workflow
if [[ -f "$REPO_DIR/.github/workflows/release.yml" ]]; then
    success "release.yml exists"
else
    error ".github/workflows/release.yml not found"
fi

# No composer.lock
if [[ -f "$REPO_DIR/composer.lock" ]]; then
    error "composer.lock must not exist in skill repos"
else
    success "No composer.lock"
fi

# --- composer.json checks ---
if [[ -f "$REPO_DIR/composer.json" ]]; then
    success "composer.json exists"

    # Type
    if grep -q '"type".*"ai-agent-skill"' "$REPO_DIR/composer.json"; then
        success "composer.json type is ai-agent-skill"
    else
        error "composer.json type must be 'ai-agent-skill'"
    fi

    # Name must match GitHub repo name (netresearch/{repo-name})
    COMP_NAME=$(python3 -c "import json; print(json.load(open('$REPO_DIR/composer.json')).get('name',''))" 2>/dev/null || echo "")
    REPO_NAME=""
    if [[ -n "${GITHUB_REPOSITORY:-}" ]]; then
        REPO_NAME="${GITHUB_REPOSITORY#*/}"
    elif git -C "$REPO_DIR" remote get-url origin &>/dev/null; then
        REMOTE_URL=$(git -C "$REPO_DIR" remote get-url origin 2>/dev/null)
        REPO_NAME=$(basename "$REMOTE_URL" .git)
    fi
    if [[ -n "$REPO_NAME" ]]; then
        EXPECTED_NAME="netresearch/$REPO_NAME"
        if [[ "$COMP_NAME" == "$EXPECTED_NAME" ]]; then
            success "composer.json name matches repo: $COMP_NAME"
        else
            error "composer.json name must match repo name: expected '$EXPECTED_NAME', got '$COMP_NAME'"
        fi
    elif [[ "$COMP_NAME" =~ ^netresearch/.*-skill$ ]]; then
        success "composer.json name: $COMP_NAME (repo name check skipped - no git remote)"
    else
        error "composer.json name must match netresearch/{repo-name}: $COMP_NAME"
    fi

    # Plugin dependency
    if grep -q "composer-agent-skill-plugin" "$REPO_DIR/composer.json"; then
        success "composer.json requires skill plugin"
    else
        warning "composer.json should require netresearch/composer-agent-skill-plugin"
    fi

    # ai-agent-skill extra path(s) exist (supports both string and array values)
    SKILL_PATH_ERRORS=$(python3 -c "
import json, os
data = json.load(open('$REPO_DIR/composer.json'))
val = data.get('extra', {}).get('ai-agent-skill', '')
paths = val if isinstance(val, list) else [val] if val else []
if not paths:
    print('MISSING')
else:
    for p in paths:
        if not os.path.isfile(os.path.join('$REPO_DIR', p)):
            print('NOTFOUND:' + p)
        else:
            print('OK:' + p)
" 2>/dev/null || echo "ERROR")
    if [[ "$SKILL_PATH_ERRORS" == "MISSING" ]]; then
        error "composer.json missing extra.ai-agent-skill"
    elif [[ "$SKILL_PATH_ERRORS" == "ERROR" ]]; then
        error "composer.json extra.ai-agent-skill could not be parsed"
    else
        while IFS= read -r line; do
            case "$line" in
                OK:*) success "composer.json skill path exists: ${line#OK:}" ;;
                NOTFOUND:*) error "composer.json skill path missing: ${line#NOTFOUND:}" ;;
            esac
        done <<< "$SKILL_PATH_ERRORS"
    fi
else
    error "composer.json not found"
fi

# --- plugin.json checks ---
PLUGIN_FILE="$REPO_DIR/.claude-plugin/plugin.json"
if [[ -f "$PLUGIN_FILE" ]]; then
    success "plugin.json exists"

    # Name matches SKILL.md name (only for single-skill repos)
    PLUGIN_NAME=$(python3 -c "import json; print(json.load(open('$PLUGIN_FILE')).get('name',''))" 2>/dev/null || echo "")
    SKILL_COUNT=$(python3 -c "import json; print(len(json.load(open('$PLUGIN_FILE')).get('skills',[])))" 2>/dev/null || echo "1")
    if [[ "$SKILL_COUNT" -le 1 ]]; then
        if [[ -n "$NAME" ]] && [[ "$PLUGIN_NAME" == "$NAME" ]]; then
            success "plugin.json name matches SKILL.md: $PLUGIN_NAME"
        elif [[ -n "$NAME" ]]; then
            error "plugin.json name '$PLUGIN_NAME' does not match SKILL.md name '$NAME'"
        fi
    else
        success "plugin.json is multi-skill ($SKILL_COUNT skills), name check skipped"
    fi

    # Skills is array
    SKILLS_TYPE=$(python3 -c "import json; s=json.load(open('$PLUGIN_FILE')).get('skills'); print('array' if isinstance(s, list) else type(s).__name__)" 2>/dev/null || echo "unknown")
    if [[ "$SKILLS_TYPE" == "array" ]]; then
        success "plugin.json skills is array"

        # Check each skill path exists as directory
        MISSING_PATHS=$(python3 -c "
import json, os
data = json.load(open('$PLUGIN_FILE'))
for path in data.get('skills', []):
    full = os.path.join('$REPO_DIR', path)
    if not os.path.isdir(full):
        print(path)
" 2>/dev/null || true)
        if [[ -z "$MISSING_PATHS" ]]; then
            success "All plugin.json skill paths exist"
        else
            while IFS= read -r p; do
                error "plugin.json skill path missing: $p"
            done <<< "$MISSING_PATHS"
        fi
    else
        error "plugin.json skills must be an array (got: $SKILLS_TYPE)"
    fi

    # Author URL
    AUTHOR_URL=$(python3 -c "import json; print(json.load(open('$PLUGIN_FILE')).get('author',{}).get('url',''))" 2>/dev/null || echo "")
    if [[ -n "$AUTHOR_URL" ]]; then
        AUTHOR_URL_CLEAN="${AUTHOR_URL%/}"
        # Netresearch DTT GmbH was renamed Lufox Digital GmbH. Both URLs pass
        # until every skill repository carries the new one (same rule as
        # skill-repo-skill v4.5.0).
        case "$AUTHOR_URL_CLEAN" in
            https://www.lufox.de|https://www.netresearch.de)
                success "plugin.json author.url is correct" ;;
            *)
                error "plugin.json author.url must be https://www.lufox.de or https://www.netresearch.de (got: $AUTHOR_URL)" ;;
        esac
    fi
else
    error ".claude-plugin/plugin.json not found"
fi

# --- README.md quality checks (warnings only) ---
if [[ -f "$REPO_DIR/README.md" ]]; then
    # Either company name passes while the fleet moves from Netresearch to Lufox.
    if grep -qE "Lufox|Netresearch" "$REPO_DIR/README.md"; then
        success "README.md names the company (Lufox or Netresearch)"
    else
        warning "README.md should contain Lufox credits"
    fi
    if grep -qi "## Installation" "$REPO_DIR/README.md"; then
        success "README.md has Installation section"
    else
        warning "README.md should have Installation section"
    fi
fi

# --- Summary ---
echo ""
echo "========================================"
echo "Validation Summary"
echo "========================================"
echo -e "Errors:   ${RED}$ERRORS${NC}"
echo -e "Warnings: ${YELLOW}$WARNINGS${NC}"

if [[ $ERRORS -eq 0 ]]; then
    echo -e "${GREEN}Skill repository is valid!${NC}"
    exit 0
else
    echo -e "${RED}Skill repository has $ERRORS error(s) that must be fixed.${NC}"
    exit 1
fi
