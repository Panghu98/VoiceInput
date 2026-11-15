import React from "react";
import { createRoot } from "react-dom/client";

async function mount() {
  const preview = new URLSearchParams(window.location.search).get("concept") === "apple-settings";
  const module = preview ? await import("./apple-settings/Main.jsx") : await import("./App.jsx");
  if (!preview) await import("./styles.css");
  if (preview) document.title = "声流 · 设置交互预览";
  const App = module.App;
  createRoot(document.getElementById("root")).render(<React.StrictMode><App /></React.StrictMode>);
}
mount();
