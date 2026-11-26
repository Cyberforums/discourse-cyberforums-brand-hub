#!/usr/bin/env node
/**
 * Validation suite for discourse-cyberforums-brand-hub (Discourse 2026.11 Theme Component).
 * Verifies:
 *   1. about.json schema & semantic version
 *   2. settings.yml keys & embedded brand_hub_matrix_json integrity
 *   3. locales/zh_CN.yml & locales/en.yml symmetry
 *   4. common/common.scss scoping (.cf-brand-hub*), zero full-width semicolons, CJK 400 weight rule, file budget
 *   5. .gjs files structure (outlet mount, URL sanitizer, no inline <style>, file budget)
 *   6. Sync consistency with configs/cyberforums-product-matrix.yml via generate-settings-json.py --check
 */

import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const rootDir = path.resolve(__dirname, "..");

let passed = 0;
const failures = [];

function check(name, condition, detail = "") {
  if (condition) {
    passed += 1;
    console.log(`[PASS] ${name}`);
  } else {
    failures.push(`${name}${detail ? `: ${detail}` : ""}`);
    console.error(`[FAIL] ${name}${detail ? `: ${detail}` : ""}`);
  }
}

function readRel(relPath) {
  return fs.readFileSync(path.join(rootDir, relPath), "utf8");
}

// 1. about.json
const about = JSON.parse(readRel("about.json"));
check("about.json component flag is true", about.component === true);
check("about.json name is non-empty", typeof about.name === "string" && about.name.length > 0);
check("about.json theme_version is semver", /^\d+\.\d+\.\d+$/.test(about.theme_version || ""));
check("about.json minimum_discourse_version present", typeof about.minimum_discourse_version === "string");

// 2. settings.yml & JSON parse via Python PyYAML (no npm deps required)
const settingsParsedRaw = execFileSync(
  "python3",
  [
    "-c",
    "import yaml, json, sys; print(json.dumps(yaml.safe_load(open(sys.argv[1], encoding='utf-8'))))",
    path.join(rootDir, "settings.yml"),
  ],
  { encoding: "utf8" }
);
const settings = JSON.parse(settingsParsedRaw);
for (const key of [
  "brand_hub_enabled",
  "plugin_outlet",
  "show_on_subcategories",
  "show_stage_badge",
  "hide_legacy_category_banner",
  "header_brand_logo_enabled",
  "polish_categories_page",
  "brand_hub_matrix_json",
]) {
  check(`settings.yml defines ${key}`, Object.hasOwn(settings, key));
}

const matrixPayload = JSON.parse(settings.brand_hub_matrix_json.default);
check(
  "settings.yml brand_hub_matrix_json has >= 20 products",
  Array.isArray(matrixPayload.products) && matrixPayload.products.length >= 20,
  `got ${matrixPayload.products?.length}`
);

const privateGuardIds = new Set([3, 23, 56]);
const leakedPrivates = (matrixPayload.products || []).filter((p) =>
  privateGuardIds.has(Number(p.category_id))
);
check("brand_hub_matrix_json leaks 0 private categories", leakedPrivates.length === 0);

const badColors = (matrixPayload.products || []).filter(
  (p) => !/^#[0-9a-fA-F]{6}$/.test(p.accent_color || "")
);
check("all accent_color values are valid #RRGGBB", badColors.length === 0);

const longTaglines = (matrixPayload.products || []).filter(
  (p) => !p.tagline || p.tagline.length > 24
);
check("all taglines are non-empty and <= 24 chars", longTaglines.length === 0);

// 3. locales symmetry
for (const locFile of ["locales/zh_CN.yml", "locales/en.yml"]) {
  const locData = JSON.parse(
    execFileSync(
      "python3",
      [
        "-c",
        "import yaml, json, sys; print(json.dumps(yaml.safe_load(open(sys.argv[1], encoding='utf-8'))))",
        path.join(rootDir, locFile),
      ],
      { encoding: "utf8" }
    )
  );
  const topLocale = Object.keys(locData)[0];
  const links = locData[topLocale]?.brand_hub?.links || {};
  check(
    `${locFile} defines all 4 quick link labels`,
    ["official", "docs", "voting", "changelog"].every((k) => typeof links[k] === "string" && links[k].length > 0)
  );
}

// 4. common/common.scss scoping, CJK 400 weight, syntax hygiene, line budget
const scss = readRel("common/common.scss");
const scssLines = scss.split("\n");
check("common.scss within 800-line budget", scssLines.length <= 800, `lines=${scssLines.length}`);
check("common.scss has zero Chinese full-width semicolons", !scss.includes("；"));
check("common.scss has zero double semicolons", !scss.includes(";;"));
check(
  "common.scss forbids bold font-weight (500/600/700/bold)",
  !/font-weight\s*:\s*(500|600|700|800|900|bold)\b/i.test(scss)
);
check("common.scss has zero !important overrides", !scss.includes("!important"));
check("common.scss uses Discourse theme polarity CSS vars", scss.includes("var(--secondary)") && scss.includes("var(--primary)"));

// Verify every top-level selector in common.scss is scoped to .cf-brand-hub* or body.cf-brand-hub-active or @media
const topSelectors = [];
let depth = 0;
for (const rawLine of scssLines) {
  const line = rawLine.trim();
  if (!line || line.startsWith("//")) {
    continue;
  }
  if (depth === 0 && line.includes("{")) {
    const sel = line.slice(0, line.indexOf("{")).trim();
    if (sel && !sel.startsWith("@")) {
      topSelectors.push(sel);
    }
  }
  for (const ch of line) {
    if (ch === "{") depth += 1;
    if (ch === "}") depth = Math.max(0, depth - 1);
  }
}
const unscoped = topSelectors.filter(
  (s) =>
    !s.startsWith(".cf-brand-hub") &&
    !s.startsWith(".cf-header-brand") &&
    !s.startsWith("body.cf-brand-hub-active") &&
    !s.startsWith("body.cf-categories-polished") &&
    !s.startsWith("body.discourse-boards-board") &&
    !s.startsWith("html body.discourse-boards-board") &&
    !s.startsWith("html:has(body.discourse-boards-board)")
);
check(
  "common.scss has zero unscoped global selectors",
  unscoped.length === 0,
  unscoped.join(", ")
);
check("common.scss brace nesting balanced", depth === 0, `final depth=${depth}`);

// 5. .gjs components & initializer checks
const initGjs = readRel("javascripts/discourse/api-initializers/cyberforums-brand-hub.gjs");
const compGjs = readRel("javascripts/discourse/components/brand-hub-header.gjs");
const homeLogoGjs = readRel("javascripts/discourse/components/brand-home-logo.gjs");

check("initializer within 180-line thin-shell budget", initGjs.split("\n").length <= 180);
check("initializer calls apiInitializer & api.renderInOutlet", initGjs.includes("apiInitializer") && initGjs.includes("api.renderInOutlet"));
check("initializer mounts BrandHomeLogo into home-logo", initGjs.includes('"home-logo"') && initGjs.includes("BrandHomeLogo"));
check("brand-hub-header.gjs within 500-line budget", compGjs.split("\n").length <= 500);
check("brand-home-logo.gjs within 500-line budget", homeLogoGjs.split("\n").length <= 500);
check("brand-home-logo.gjs yields default logo when inactive", homeLogoGjs.includes("{{yield}}"));
check("brand-hub-header.gjs has zero inline <style> tags", !/<style\b/i.test(compGjs) && !/<style\b/i.test(homeLogoGjs));
check("brand-hub-header.gjs validates URLs & HEX accent color", compGjs.includes("isSafeUrl") && compGjs.includes("HEX_COLOR_RE"));
check("brand-hub-header.gjs skips read_restricted categories", compGjs.includes("read_restricted"));
check("brand-hub-header.gjs uses glimmer <template>", compGjs.includes("<template>") && compGjs.includes("</template>"));
check("brand-hub-header.gjs external links set rel='noopener noreferrer'", compGjs.includes('rel="noopener noreferrer"'));

// 6. Drift check against linuxjoy/configs/cyberforums-product-matrix.yml
try {
  execFileSync("python3", [path.join(rootDir, "scripts/generate-settings-json.py"), "--check"], {
    stdio: "pipe",
  });
  check("settings.yml in sync with configs/cyberforums-product-matrix.yml", true);
} catch (err) {
  check(
    "settings.yml in sync with configs/cyberforums-product-matrix.yml",
    false,
    (err.stderr || err.stdout || err.message).toString().trim()
  );
}

console.log(`\nSummary: ${passed} passed, ${failures.length} failed.`);
if (failures.length > 0) {
  process.exit(1);
}
