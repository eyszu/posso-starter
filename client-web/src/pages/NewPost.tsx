import { useNavigate } from "@solidjs/router";
import { Show, createMemo, createSignal, onCleanup } from "solid-js";
import ImageInput from "../components/ImageInput";
import PostCard from "../components/PostCard";
import TextField from "../components/TextField";
import { api, errorMessage, type Post } from "../lib/api";
import { usePageTitle } from "../lib/title";

export default function NewPost() {
  usePageTitle(() => "Write a post");
  const navigate = useNavigate();

  const [title, setTitle] = createSignal("");
  const [body, setBody] = createSignal("");
  const [file, setFile] = createSignal<File | null>(null);
  const [busy, setBusy] = createSignal(false);
  const [error, setError] = createSignal("");

  const previewUrl = createMemo(() => {
    const current = file();
    if (!current) return undefined;
    const url = URL.createObjectURL(current);
    onCleanup(() => URL.revokeObjectURL(url));
    return url;
  });

  const now = new Date().toISOString();
  const previewPost = (): Post => ({
    id: 0,
    user_id: 0,
    title: title().trim() || "Your title",
    body: body().trim() || "The first lines of your post show up here, just as they will in the feed.",
    image_url: previewUrl() ?? null,
    created_at: now,
  });

  const submit = async (e: SubmitEvent) => {
    e.preventDefault();
    setError("");
    setBusy(true);
    try {
      const form = new FormData();
      form.append("title", title().trim());
      form.append("body", body().trim());
      const image = file();
      if (image) form.append("image", image);
      const post = await api.createPost(form);
      navigate(`/posts/${post.id}`);
    } catch (err) {
      setError(errorMessage(err));
      setBusy(false);
    }
  };

  return (
    <>
      <h1 class="page-title">Write a post</h1>
      <div class="editor">
        <form class="form" onSubmit={submit}>
          <TextField
            label="Title"
            name="title"
            required
            maxLength={200}
            value={title()}
            onInput={(e) => setTitle(e.currentTarget.value)}
          />
          <div class="field">
            <label for="post-body">Post</label>
            <textarea
              id="post-body"
              name="body"
              required
              rows={10}
              maxLength={50000}
              value={body()}
              onInput={(e) => setBody(e.currentTarget.value)}
            />
            <p class="hint">Leave a blank line between paragraphs.</p>
          </div>
          <ImageInput file={file()} previewUrl={previewUrl()} onChange={(image) => {
              setFile(image);
              setError("");
            }}
            onInvalid={setError} />
          <Show when={error()}>
            <p class="notice notice-error" role="alert">
              {error()}
            </p>
          </Show>
          <div class="actions">
            <button class="btn btn-primary" type="submit" disabled={busy()}>
              {busy() ? "Publishing…" : "Publish post"}
            </button>
          </div>
        </form>

        <aside class="editor-preview" aria-label="Feed preview">
          <p class="preview-label">How it looks in the feed</p>
          <PostCard post={previewPost()} preview />
        </aside>
      </div>
    </>
  );
}
