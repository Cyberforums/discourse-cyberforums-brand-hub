import Component from "@glimmer/component";
import { action } from "@ember/object";
import didInsert from "@ember/render-modifiers/modifiers/did-insert";
import didUpdate from "@ember/render-modifiers/modifiers/did-update";
import willDestroy from "@ember/render-modifiers/modifiers/will-destroy";
import { service } from "@ember/service";
import { trustHTML } from "@ember/template";
import icon from "discourse/helpers/d-icon";
import { getURLWithCDN } from "discourse/lib/get-url";
import Category from "discourse/models/category";
import { i18n } from "discourse-i18n";

const HEX_COLOR_RE = /^#[0-9a-fA-F]{6}$/;

function isSafeUrl(url) {
  if (typeof url !== "string") {
    return false;
  }
  const trimmed = url.trim();
  if (!trimmed) {
    return false;
  }
  if (trimmed.startsWith("https://") || trimmed.startsWith("http://")) {
    return true;
  }
  return trimmed.startsWith("/") && !trimmed.startsWith("//");
}

function isExternalUrl(url) {
  return typeof url === "string" && /^https?:\/\//i.test(url.trim());
}

function parseMatrixJson(raw) {
  if (!raw || typeof raw !== "string") {
    return { byId: new Map(), bySlug: new Map() };
  }
  try {
    const parsed = JSON.parse(raw);
    const items = Array.isArray(parsed)
      ? parsed
      : Array.isArray(parsed?.products)
        ? parsed.products
        : [];
    const byId = new Map();
    const bySlug = new Map();
    for (const item of items) {
      if (!item || typeof item !== "object") {
        continue;
      }
      const id = Number(item.category_id);
      if (Number.isInteger(id) && id > 0) {
        byId.set(id, item);
      }
      if (typeof item.slug === "string" && item.slug.trim()) {
        bySlug.set(item.slug.trim().toLowerCase(), item);
      }
    }
    return { byId, bySlug };
  } catch {
    return { byId: new Map(), bySlug: new Map() };
  }
}

export default class BrandHubHeader extends Component {
  @service router;
  @service site;

  #cachedRaw = null;
  #cachedIndex = { byId: new Map(), bySlug: new Map() };

  get matrixIndex() {
    const raw = settings.brand_hub_matrix_json || "";
    if (raw !== this.#cachedRaw) {
      this.#cachedRaw = raw;
      this.#cachedIndex = parseMatrixJson(raw);
    }
    return this.#cachedIndex;
  }

  get currentCategory() {
    const slugPath =
      this.router?.currentRoute?.params?.category_slug_path_with_id;
    if (slugPath) {
      return Category.findBySlugPathWithID(slugPath);
    }
    if (this.args?.outletArgs?.category) {
      return this.args.outletArgs.category;
    }
    return null;
  }

  get matchedEntry() {
    if (!settings.brand_hub_enabled) {
      return null;
    }
    const category = this.currentCategory;
    if (!category || category.read_restricted) {
      return null;
    }

    const { byId, bySlug } = this.matrixIndex;
    const direct =
      byId.get(category.id) ||
      (category.slug ? bySlug.get(category.slug.toLowerCase()) : null);

    if (direct) {
      return {
        product: direct,
        isSubcategory: false,
        subcategoryName: null,
        parentUrl: null,
      };
    }

    if (settings.show_on_subcategories && category.parentCategory) {
      const parent = category.parentCategory;
      if (parent.read_restricted) {
        return null;
      }
      const parentMatch =
        byId.get(parent.id) ||
        (parent.slug ? bySlug.get(parent.slug.toLowerCase()) : null);
      if (parentMatch) {
        return {
          product: parentMatch,
          isSubcategory: true,
          subcategoryName: category.name,
          parentUrl: parent.url,
        };
      }
    }

    return null;
  }

  get shouldRender() {
    return Boolean(this.matchedEntry);
  }

  get product() {
    return this.matchedEntry?.product || null;
  }

  get accentStyle() {
    const rawColor = this.product?.accent_color || "#356aea";
    const safeColor = HEX_COLOR_RE.test(rawColor) ? rawColor : "#356aea";
    return trustHTML(`--cf-brand-accent: ${safeColor};`);
  }

  get logoUrl() {
    const productLogo = this.product?.logo_url;
    const categoryLogo =
      this.currentCategory?.uploaded_logo?.url ||
      this.currentCategory?.parentCategory?.uploaded_logo?.url;
    const raw = productLogo || categoryLogo;
    if (!raw || !isSafeUrl(raw)) {
      return null;
    }
    return raw.startsWith("/") ? getURLWithCDN(raw) : raw;
  }

  get logoDarkUrl() {
    const productLogo = this.product?.logo_dark_url;
    const categoryLogo =
      this.currentCategory?.uploaded_logo_dark?.url ||
      this.currentCategory?.parentCategory?.uploaded_logo_dark?.url;
    const raw = productLogo || categoryLogo;
    if (!raw || !isSafeUrl(raw)) {
      return this.logoUrl;
    }
    return raw.startsWith("/") ? getURLWithCDN(raw) : raw;
  }

  get hasDistinctDarkLogo() {
    return Boolean(this.logoDarkUrl && this.logoDarkUrl !== this.logoUrl);
  }

  get navAriaLabel() {
    return i18n(themePrefix("brand_hub.nav_aria_label"));
  }

  get monogram() {
    const name = (this.product?.name || this.currentCategory?.name || "CF")
      .replace(/[^A-Za-z0-9\u4e00-\u9fa5]/g, "")
      .trim();
    return name.slice(0, 2).toUpperCase() || "CF";
  }

  get showSecondaryZhName() {
    const en = (this.product?.name || "").trim();
    const zh = (this.product?.display_name_zh || "").trim();
    return Boolean(zh && zh !== en);
  }

  get stageBadgeLabel() {
    if (!settings.show_stage_badge) {
      return null;
    }
    const stage = this.product?.stage;
    if (stage === "beta") {
      return i18n(themePrefix("brand_hub.stage.beta"));
    }
    if (stage === "incubating") {
      return i18n(themePrefix("brand_hub.stage.incubating"));
    }
    return null;
  }

  get stageBadgeModifier() {
    const stage = this.product?.stage;
    if (stage === "beta" || stage === "incubating") {
      return `cf-brand-hub__stage--${stage}`;
    }
    return "";
  }

  get quickLinks() {
    const links = this.product?.links || {};
    const candidates = [
      {
        key: "official",
        label: i18n(themePrefix("brand_hub.links.official")),
        url: links.official_url,
        iconName: "globe",
      },
      {
        key: "docs",
        label: i18n(themePrefix("brand_hub.links.docs")),
        url: links.docs_url,
        iconName: "book",
      },
      {
        key: "voting",
        label: i18n(themePrefix("brand_hub.links.voting")),
        url: links.voting_url,
        iconName: "thumbs-up",
      },
      {
        key: "changelog",
        label: i18n(themePrefix("brand_hub.links.changelog")),
        url: links.changelog_url,
        iconName: "list",
      },
    ];

    return candidates
      .filter((item) => isSafeUrl(item.url))
      .map((item) => ({
        ...item,
        external: isExternalUrl(item.url),
      }));
  }

  @action
  syncBodyClass() {
    const active =
      this.shouldRender && Boolean(settings.hide_legacy_category_banner);
    document.body.classList.toggle("cf-brand-hub-active", active);
  }

  @action
  clearBodyClass() {
    document.body.classList.remove("cf-brand-hub-active");
  }

  <template>
    <div
      class="cf-brand-hub-anchor"
      {{didInsert this.syncBodyClass}}
      {{didUpdate this.syncBodyClass this.shouldRender}}
      {{willDestroy this.clearBodyClass}}
    >
      {{#if this.shouldRender}}
        <section
          class="cf-brand-hub"
          data-cf-brand-slug={{this.product.slug}}
          data-cf-brand-stage={{this.product.stage}}
          style={{this.accentStyle}}
          aria-label={{this.product.name}}
        >
          <div class="cf-brand-hub__inner">
            <div class="cf-brand-hub__identity">
              <div class="cf-brand-hub__mark" aria-hidden="true">
                {{#if this.logoUrl}}
                  {{#if this.hasDistinctDarkLogo}}
                    <img
                      class="cf-brand-hub__logo cf-brand-hub__logo--light"
                      src={{this.logoUrl}}
                      alt={{this.product.name}}
                      width="36"
                      height="36"
                      loading="eager"
                      decoding="async"
                    />
                    <img
                      class="cf-brand-hub__logo cf-brand-hub__logo--dark"
                      src={{this.logoDarkUrl}}
                      alt={{this.product.name}}
                      width="36"
                      height="36"
                      loading="eager"
                      decoding="async"
                    />
                  {{else}}
                    <img
                      class="cf-brand-hub__logo"
                      src={{this.logoUrl}}
                      alt={{this.product.name}}
                      width="36"
                      height="36"
                      loading="eager"
                      decoding="async"
                    />
                  {{/if}}
                {{else}}
                  <span class="cf-brand-hub__monogram">{{this.monogram}}</span>
                {{/if}}
              </div>

              <div class="cf-brand-hub__copy">
                <div class="cf-brand-hub__title-row">
                  <h2 class="cf-brand-hub__name">{{this.product.name}}</h2>
                  {{#if this.showSecondaryZhName}}
                    <span class="cf-brand-hub__zh-name">
                      {{this.product.display_name_zh}}
                    </span>
                  {{/if}}
                  {{#if this.matchedEntry.isSubcategory}}
                    <span class="cf-brand-hub__sep" aria-hidden="true">/</span>
                    <span class="cf-brand-hub__sub-name">
                      {{this.matchedEntry.subcategoryName}}
                    </span>
                  {{/if}}
                  {{#if this.stageBadgeLabel}}
                    <span
                      class="cf-brand-hub__stage {{this.stageBadgeModifier}}"
                    >
                      {{this.stageBadgeLabel}}
                    </span>
                  {{/if}}
                </div>
                {{#if this.product.tagline}}
                  <p class="cf-brand-hub__tagline">{{this.product.tagline}}</p>
                {{/if}}
              </div>
            </div>

            {{#if this.quickLinks.length}}
              <nav
                class="cf-brand-hub__links"
                aria-label={{this.navAriaLabel}}
              >
                {{#each this.quickLinks as |link|}}
                  {{#if link.external}}
                    <a
                      class="cf-brand-hub__link cf-brand-hub__link--{{link.key}}"
                      href={{link.url}}
                      target="_blank"
                      rel="noopener noreferrer"
                    >
                      {{icon link.iconName class="cf-brand-hub__link-icon"}}
                      <span class="cf-brand-hub__link-label">{{link.label}}</span>
                      {{icon
                        "arrow-up-right-from-square"
                        class="cf-brand-hub__ext-icon"
                      }}
                    </a>
                  {{else}}
                    <a
                      class="cf-brand-hub__link cf-brand-hub__link--{{link.key}}"
                      href={{link.url}}
                    >
                      {{icon link.iconName class="cf-brand-hub__link-icon"}}
                      <span class="cf-brand-hub__link-label">{{link.label}}</span>
                    </a>
                  {{/if}}
                {{/each}}
              </nav>
            {{/if}}
          </div>
        </section>
      {{/if}}
    </div>
  </template>
}
