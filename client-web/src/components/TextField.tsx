import { Show, createUniqueId, splitProps, type JSX } from "solid-js";

type Props = JSX.InputHTMLAttributes<HTMLInputElement> & { label: string; hint?: string };

export default function TextField(props: Props) {
  const [own, input] = splitProps(props, ["label", "hint"]);
  const id = createUniqueId();
  return (
    <div class="field">
      <label for={id}>{own.label}</label>
      <input id={id} aria-describedby={own.hint ? `${id}-hint` : undefined} {...input} />
      <Show when={own.hint}>
        <p class="hint" id={`${id}-hint`}>
          {own.hint}
        </p>
      </Show>
    </div>
  );
}
