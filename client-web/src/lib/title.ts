import { createEffect } from "solid-js";

const SITE = "starter";

/** Keeps the browser tab title in sync with the current page. */
export function usePageTitle(title: () => string | undefined): void {
  createEffect(() => {
    const value = title();
    document.title = value ? `${value} - ${SITE}` : SITE;
  });
}
