import { A } from "@solidjs/router";
import { Show } from "solid-js";
import { assetUrl, type Post } from "../lib/api";
import { excerpt, formatDate } from "../lib/format";

/**
 * One post in the feed. Posts with a picture lead with the picture; text-only
 * posts lead with their opening words set large on a colour tile, so a feed of
 * mixed posts still reads as a set. `preview` renders a non-link version for
 * the editor.
 */
export default function PostCard(props: { post: Post; preview?: boolean }) {
  const image = () => assetUrl(props.post.image_url);

  const content = (
    <>
      <div class="card-media">
        <Show
          when={image()}
          fallback={<p class={`card-tile tone-${props.post.id % 4}`}>{excerpt(props.post.body, 120)}</p>}
        >
          {(src) => <img src={src()} alt="" loading="lazy" />}
        </Show>
      </div>
      <div class="card-text">
        <h2 class="card-title">{props.post.title}</h2>
        <Show when={image()}>
          <p class="card-excerpt">{excerpt(props.post.body, 140)}</p>
        </Show>
        <time class="card-date" datetime={props.post.created_at}>
          {formatDate(props.post.created_at)}
        </time>
      </div>
    </>
  );

  return props.preview ? (
    <article class="card">{content}</article>
  ) : (
    <article class="card">
      <A href={`/posts/${props.post.id}`} class="card-link">
        {content}
      </A>
    </article>
  );
}
