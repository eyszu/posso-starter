import { Show, createSignal } from "solid-js";
import { IMAGE_TYPES, MAX_UPLOAD_BYTES, MAX_UPLOAD_MB } from "../lib/config";

function formatSize(bytes: number): string {
  return bytes < 1024 * 1024 ? `${Math.max(1, Math.round(bytes / 1024))} KB` : `${(bytes / 1024 / 1024).toFixed(1)} MB`;
}

interface Props {
  file: File | null;
  /** Object URL for `file`, created by the parent so other parts of the page can show it too. */
  previewUrl: string | undefined;
  onChange: (file: File | null) => void;
  onInvalid: (message: string) => void;
}

/** A click-or-drop image picker. The box is 4:3, the same crop the feed uses. */
export default function ImageInput(props: Props) {
  const [dragging, setDragging] = createSignal(false);
  let input: HTMLInputElement | undefined;

  const pick = (file: File | undefined) => {
    if (!file) return;
    if (!(IMAGE_TYPES as readonly string[]).includes(file.type)) {
      props.onInvalid("Use a JPEG, PNG, GIF or WebP image.");
      return;
    }
    if (file.size > MAX_UPLOAD_BYTES) {
      props.onInvalid(`That image is ${formatSize(file.size)}. The limit is ${MAX_UPLOAD_MB} MB.`);
      return;
    }
    props.onChange(file);
  };

  const remove = () => {
    if (input) input.value = "";
    props.onChange(null);
  };

  return (
    <div class="field">
      <span class="label" id="image-label">
        Image <span class="optional">(optional)</span>
      </span>
      <label
        class="dropzone"
        classList={{ filled: !!props.previewUrl, dragging: dragging() }}
        onDragOver={(e) => {
          e.preventDefault();
          setDragging(true);
        }}
        onDragLeave={() => setDragging(false)}
        onDrop={(e) => {
          e.preventDefault();
          setDragging(false);
          pick(e.dataTransfer?.files[0]);
        }}
      >
        <input
          ref={input}
          type="file"
          class="visually-hidden"
          accept={IMAGE_TYPES.join(",")}
          aria-labelledby="image-label"
          onChange={(e) => {
            pick(e.currentTarget.files?.[0]);
            // Picking an invalid file leaves the previous choice in place.
            if (!e.currentTarget.files?.length) e.currentTarget.value = "";
          }}
        />
        <Show
          when={props.previewUrl}
          fallback={
            <span class="dropzone-empty">
              <strong>Add an image</strong>
              <span>
                Drop a file here or browse. JPEG, PNG, GIF or WebP, up to {MAX_UPLOAD_MB} MB.
              </span>
            </span>
          }
        >
          {(url) => <img src={url()} alt="Selected image preview" />}
        </Show>
      </label>
      <Show when={props.file}>
        {(file) => (
          <p class="dropzone-bar">
            <span class="dropzone-name">
              {file().name} ({formatSize(file().size)})
            </span>
            <button type="button" class="link-btn" onClick={remove}>
              Remove image
            </button>
          </p>
        )}
      </Show>
    </div>
  );
}
