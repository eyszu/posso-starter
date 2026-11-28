import { A } from "@solidjs/router";
import { For, Show, createSignal, onMount } from "solid-js";
import PostCard from "../components/PostCard";
import { api, errorMessage, type Post } from "../lib/api";
import { useAuth } from "../lib/auth";
import { usePageTitle } from "../lib/title";

export default function Home() {
  usePageTitle(() => undefined);
  const auth = useAuth();

  const [posts, setPosts] = createSignal<Post[]>([]);
  const [next, setNext] = createSignal<number | null>(null);
  const [loading, setLoading] = createSignal(true);
  const [error, setError] = createSignal("");

  const load = async (before?: number | null) => {
    setLoading(true);
    setError("");
    try {
      const page = await api.listPosts(before);
      setPosts((current) => [...current, ...page.posts]);
      setNext(page.next_before);
    } catch (err) {
      setError(errorMessage(err));
    } finally {
      setLoading(false);
    }
  };

  onMount(() => load());

  return (
    <>
      <h1 class="page-title">Latest posts</h1>

      <Show when={error()}>
        <p class="notice notice-error" role="alert">
          {error()}{" "}
          <button type="button" class="link-btn" onClick={() => load(next())}>
            Try again
          </button>
        </p>
      </Show>

      <Show when={posts().length > 0}>
        <div class="feed">
          <For each={posts()}>{(post) => <PostCard post={post} />}</For>
        </div>
      </Show>

      <Show when={!loading() && !error() && posts().length === 0}>
        <div class="empty">
          <p class="empty-title">No posts yet.</p>
          <Show
            when={auth.user()}
            fallback={
              <p>
                <A href="/register">Create an account</A> to write the first one.
              </p>
            }
          >
            <p>
              <A href="/write">Write the first post.</A>
            </p>
          </Show>
        </div>
      </Show>

      <Show when={loading()}>
        <p class="muted" role="status">
          Loading posts…
        </p>
      </Show>

      <Show when={next() !== null && !loading() && !error()}>
        <p class="more">
          <button type="button" class="btn btn-secondary" onClick={() => load(next())}>
            Load more posts
          </button>
        </p>
      </Show>
    </>
  );
}
