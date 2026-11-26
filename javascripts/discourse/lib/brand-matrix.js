import { getOwner } from "@ember/owner";
import Category from "discourse/models/category";

export const HEX_COLOR_RE = /^#[0-9a-fA-F]{6}$/;

export function isSafeUrl(url) {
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

export function isExternalUrl(url) {
  return typeof url === "string" && /^https?:\/\//i.test(url.trim());
}

export function parseMatrixJson(raw) {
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

export function resolveCurrentCategory(owner, router, outletCategory = null) {
  const route = router?.currentRoute;
  const routeName = router?.currentRouteName || "";

  // 1. Category discovery routes
  const slugPath = route?.params?.category_slug_path_with_id;
  if (slugPath) {
    return Category.findBySlugPathWithID(slugPath);
  }

  // 2. Topic routes (inherit topic's category for top-left brand header logo)
  if (routeName.startsWith("topic.")) {
    const topicController = owner?.lookup?.("controller:topic");
    const cid = topicController?.model?.category_id;
    if (cid) {
      return Category.findById(cid);
    }
  }

  if (outletCategory) {
    return outletCategory;
  }
  return null;
}

export function matchBrandEntry(category, matrixIndex, showOnSubcategories) {
  if (!category || category.read_restricted) {
    return null;
  }

  const { byId, bySlug } = matrixIndex;
  const direct =
    byId.get(category.id) ||
    (category.slug ? bySlug.get(category.slug.toLowerCase()) : null);

  if (direct) {
    return {
      product: direct,
      category,
      isSubcategory: false,
      subcategoryName: null,
      parentUrl: category.url || `/c/${direct.slug}/${direct.category_id}`,
    };
  }

  if (showOnSubcategories && category.parentCategory) {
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
        category: parent,
        isSubcategory: true,
        subcategoryName: category.name,
        parentUrl:
          parent.url || `/c/${parentMatch.slug}/${parentMatch.category_id}`,
      };
    }
  }

  return null;
}

export function getOwnerSafe(context) {
  try {
    return getOwner(context);
  } catch {
    return null;
  }
}
