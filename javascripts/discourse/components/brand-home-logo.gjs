import Component from "@glimmer/component";
import { on } from "@ember/modifier";
import { action } from "@ember/object";
import { service } from "@ember/service";
import { trustHTML } from "@ember/template";
import icon from "discourse/helpers/d-icon";
import getURL, { getURLWithCDN } from "discourse/lib/get-url";
import { wantsNewWindow } from "discourse/lib/intercept-click";
import DiscourseURL from "discourse/lib/url";
import { i18n } from "discourse-i18n";
import {
  getOwnerSafe,
  HEX_COLOR_RE,
  isSafeUrl,
  matchBrandEntry,
  parseMatrixJson,
  resolveCurrentCategory,
} from "../lib/brand-matrix";

export default class BrandHomeLogo extends Component {
  @service router;
  @service siteSettings;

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

  get matchedEntry() {
    if (!settings.brand_hub_enabled || !settings.header_brand_logo_enabled) {
      return null;
    }
    const category = resolveCurrentCategory(getOwnerSafe(this), this.router);
    return matchBrandEntry(
      category,
      this.matrixIndex,
      Boolean(settings.show_on_subcategories)
    );
  }

  get isActive() {
    return Boolean(this.matchedEntry);
  }

  get minimized() {
    return Boolean(this.args.outletArgs?.minimized);
  }

  get product() {
    return this.matchedEntry?.product || null;
  }

  get brandCategoryUrl() {
    const url = this.matchedEntry?.parentUrl || "/";
    return url.startsWith("/") ? getURL(url) : url;
  }

  get homeUrl() {
    return getURL("/");
  }

  get homeSmallLogoUrl() {
    const raw =
      this.siteSettings.site_logo_small_url || this.siteSettings.site_logo_url;
    return raw ? getURLWithCDN(raw) : null;
  }

  get homeReturnTitle() {
    return i18n(themePrefix("brand_hub.header_home_title"));
  }

  get accentStyle() {
    const rawColor = this.product?.accent_color || "#356aea";
    const safeColor = HEX_COLOR_RE.test(rawColor) ? rawColor : "#356aea";
    return trustHTML(`--cf-brand-accent: ${safeColor};`);
  }

  get logoUrl() {
    const raw =
      this.product?.logo_url ||
      this.matchedEntry?.category?.uploaded_logo?.url;
    if (!raw || !isSafeUrl(raw)) {
      return null;
    }
    return raw.startsWith("/") ? getURLWithCDN(raw) : raw;
  }

  get logoDarkUrl() {
    const raw =
      this.product?.logo_dark_url ||
      this.matchedEntry?.category?.uploaded_logo_dark?.url;
    if (!raw || !isSafeUrl(raw)) {
      return this.logoUrl;
    }
    return raw.startsWith("/") ? getURLWithCDN(raw) : raw;
  }

  get hasDistinctDarkLogo() {
    return Boolean(this.logoDarkUrl && this.logoDarkUrl !== this.logoUrl);
  }

  get monogram() {
    const name = (this.product?.name || "CF")
      .replace(/[^A-Za-z0-9\u4e00-\u9fa5]/g, "")
      .trim();
    return name.slice(0, 2).toUpperCase() || "CF";
  }

  @action
  handleSpaLink(event) {
    if (wantsNewWindow(event)) {
      return false;
    }
    const anchor = event.target.closest("a");
    if (!anchor) {
      return false;
    }
    event.preventDefault();
    DiscourseURL.routeToTag(anchor);
  }

  <template>
    {{#if this.isActive}}
      <div
        class="title cf-header-brand {{if this.minimized 'title--minimized cf-header-brand--minimized'}}"
        data-cf-header-brand={{this.product.slug}}
        style={{this.accentStyle}}
      >
        {{#unless this.minimized}}
          <a
            href={{this.homeUrl}}
            class="cf-header-brand__home"
            title={{this.homeReturnTitle}}
            aria-label={{this.homeReturnTitle}}
            {{on "click" this.handleSpaLink}}
          >
            {{#if this.homeSmallLogoUrl}}
              <img
                src={{this.homeSmallLogoUrl}}
                alt={{this.siteSettings.title}}
                class="cf-header-brand__home-img"
                width="22"
                height="22"
              />
            {{else}}
              {{icon "house" class="cf-header-brand__home-icon"}}
            {{/if}}
          </a>
          <span class="cf-header-brand__sep" aria-hidden="true"></span>
        {{/unless}}

        <a
          href={{this.brandCategoryUrl}}
          class="cf-header-brand__link"
          title={{this.product.name}}
          {{on "click" this.handleSpaLink}}
        >
          {{#if this.logoUrl}}
            {{#if this.hasDistinctDarkLogo}}
              <img
                src={{this.logoUrl}}
                alt={{this.product.name}}
                class="cf-header-brand__logo cf-header-brand__logo--light"
                width="26"
                height="26"
                loading="eager"
                decoding="async"
              />
              <img
                src={{this.logoDarkUrl}}
                alt={{this.product.name}}
                class="cf-header-brand__logo cf-header-brand__logo--dark"
                width="26"
                height="26"
                loading="eager"
                decoding="async"
              />
            {{else}}
              <img
                src={{this.logoUrl}}
                alt={{this.product.name}}
                class="cf-header-brand__logo"
                width="26"
                height="26"
                loading="eager"
                decoding="async"
              />
            {{/if}}
          {{else}}
            <span class="cf-header-brand__monogram">{{this.monogram}}</span>
          {{/if}}

          {{#unless this.minimized}}
            <span class="cf-header-brand__name">{{this.product.name}}</span>
          {{/unless}}
        </a>
      </div>
    {{else}}
      {{yield}}
    {{/if}}
  </template>
}
