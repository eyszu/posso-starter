import { A } from "@solidjs/router";
import { usePageTitle } from "../lib/title";

export default function NotFound() {
  usePageTitle(() => "Page not found");
  return (
    <div class="empty">
      <p class="empty-title">There's no page at this address.</p>
      <p>
        <A href="/">Back to all posts</A>
      </p>
    </div>
  );
}
