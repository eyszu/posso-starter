import { A, useParams } from "@solidjs/router";
import { For, Match, Show, Switch, createResource } from "solid-js";
import { ApiError, api, assetUrl, errorMessage } from "../lib/api";
import { formatDate } from "../lib/format";
import { usePageTitle } from "../lib/title";

export default function PostPage() {
  const params = useParams();
  const [post] = createResource(() => params.id, (id) => api.getPost(id));

  usePageTitle(() => (post.error ? "Post not found" : post()?.title));

  return (
    <Switch>
      <Match when={post.error}>
        <div class="empty">
          <p class="empty-title">
            {post.error instanceof ApiError && post.error.status === 404
              ? "This post doesn't exist."
              : errorMessage(post.error)}
          </p>
          <p>
            <A href="/">Back to all posts</A>
          </p>
        </div>
      </Match>
      <Match when={post()}>
        {(p) => (
          <article class="post">
            <header class="post-head">
              <h1 class="post-title">{p().title}</h1>
              <time class="post-date" datetime={p().created_at}>
                {formatDate(p().created_at)}
              </time>
            </header>
            <Show when={assetUrl(p().image_url)}>
              {(src) => (
                <figure class="post-figure">
                  <img src={src()} alt={p().title} />
                </figure>
              )}
            </Show>
            <div class="post-body">
              <For each={p().body.split(/\n{2,}/)}>{(paragraph) => <p>{paragraph}</p>}</For>
            </div>
            <p class="post-back">
              <A href="/">Back to all posts</A>
            </p>
          </article>
        )}
      </Match>
      <Match when={post.loading}>
        <p class="muted" role="status">
          Loading post…
        </p>
      </Match>
    </Switch>
  );
}
