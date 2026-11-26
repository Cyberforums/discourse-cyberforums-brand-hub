import { apiInitializer } from "discourse/lib/api";
import BrandHomeLogo from "../components/brand-home-logo";
import BrandHubHeader from "../components/brand-hub-header";

const ALLOWED_OUTLETS = new Set([
  "discovery-list-container-top",
  "above-main-container",
  "category-navigation",
]);

export default apiInitializer("1.14.0", (api) => {
  if (!settings.brand_hub_enabled) {
    return;
  }

  const outlet = ALLOWED_OUTLETS.has(settings.plugin_outlet)
    ? settings.plugin_outlet
    : "discovery-list-container-top";

  api.renderInOutlet(outlet, BrandHubHeader);

  if (settings.header_brand_logo_enabled !== false) {
    api.renderInOutlet("home-logo", BrandHomeLogo);
  }

  if (settings.polish_categories_page !== false) {
    document.body.classList.add("cf-categories-polished");
  }
});
