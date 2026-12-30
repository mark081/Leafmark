(() => {
  "use strict";
  let library, nextID = 0;

  async function loadMermaid() {
    await window.webkit.messageHandlers.loadMermaid.postMessage(null);
    const engine = window.mermaid;
    engine.initialize({
      startOnLoad: false,
      securityLevel: "stricter",
      suppressErrorRendering: true,
      theme: "base",
      fontFamily: "-apple-system, Helvetica, sans-serif"
    });
    return engine;
  }

  function button(text, action, label = text) {
    const control = document.createElement("button");
    control.type = "button";
    control.textContent = text;
    control.title = label;
    control.setAttribute("aria-label", label);
    control.onclick = action;
    return control;
  }

  function expand(canvas, svg) {
    const dialog = document.createElement("dialog");
    dialog.className = "diagram-viewer";
    dialog.setAttribute("aria-label", "Expanded Mermaid diagram");
    const tools = document.createElement("div");
    tools.className = "diagram-tools";
    const pane = document.createElement("div");
    pane.className = "diagram-pane";
    const { width, height } = svg.viewBox.baseVal;
    let scale = 1, fit = true;
    const smaller = button("−", () => resize(scale / 1.25), "Zoom out");
    const larger = button("+", () => resize(scale * 1.25), "Zoom in");
    const percent = button("100%", () => resize(1), "Actual size");
    function resize(value) {
      const x = (pane.scrollLeft + pane.clientWidth / 2) / Math.max(1, pane.scrollWidth);
      const y = (pane.scrollTop + pane.clientHeight / 2) / Math.max(1, pane.scrollHeight);
      fit = value === undefined;
      scale = fit ? Math.min((pane.clientWidth - 32) / width, (pane.clientHeight - 32) / height, 2)
                  : Math.min(5, Math.max(0.05, value));
      svg.style.width = (width * scale) + "px";
      percent.textContent = Math.round(scale * 100) + "%";
      smaller.disabled = scale <= 0.05;
      larger.disabled = scale >= 5;
      pane.scrollLeft = x * pane.scrollWidth - pane.clientWidth / 2;
      pane.scrollTop = y * pane.scrollHeight - pane.clientHeight / 2;
    }
    tools.append(button("Fit", () => resize(), "Fit diagram"), smaller, percent, larger,
      button("Done", () => dialog.close(), "Close diagram"));
    dialog.append(tools, pane);
    document.body.append(dialog);
    // Move the single SVG so fragment references always point to its own markers.
    canvas.style.height = canvas.offsetHeight + "px";
    pane.append(svg);
    dialog.showModal();
    resize();
    const observer = new ResizeObserver(() => { if (fit && dialog.open) resize(); });
    observer.observe(pane);
    function restore() {
      window.removeEventListener("beforeprint", restore);
      dialog.onclose = null;
      dialog.close();
      observer.disconnect();
      svg.style.removeProperty("width");
      canvas.style.removeProperty("height");
      canvas.append(svg);
      dialog.remove();
    }
    dialog.onclose = restore;
    window.addEventListener("beforeprint", restore);
  }

  function showDiagram(pre, markup) {
    const svg = new DOMParser().parseFromString(markup, "image/svg+xml").documentElement;
    if (!(svg instanceof SVGSVGElement) || !svg.viewBox.baseVal.width || !svg.viewBox.baseVal.height ||
        svg.querySelector("script, foreignObject, image, iframe")) {
      throw new Error("The diagram could not be displayed as a standalone SVG.");
    }
    // Diagrams are static. Never bind author-defined callbacks or navigation.
    svg.querySelectorAll("a").forEach(link => link.replaceWith(...link.childNodes));
    svg.style.removeProperty("max-width");
    svg.style.setProperty("--diagram-width", svg.viewBox.baseVal.width / 17 + "rem");
    svg.removeAttribute("height");

    const figure = document.createElement("figure");
    figure.className = "mermaid-diagram";
    const toolbar = document.createElement("figcaption");
    toolbar.className = "diagram-tools";
    const title = document.createElement("span");
    title.textContent = "Mermaid";
    const canvas = document.createElement("div");
    canvas.className = "diagram-canvas";
    canvas.append(svg);
    const enlarge = button("Expand", () => expand(canvas, svg), "Expand diagram");
    const toggle = button("Code", () => {
      pre.hidden = !pre.hidden;
      canvas.hidden = !pre.hidden;
      enlarge.hidden = !pre.hidden;
      toggle.textContent = pre.hidden ? "Code" : "Diagram";
      toggle.title = pre.hidden ? "Show diagram code" : "Show diagram";
      toggle.setAttribute("aria-label", toggle.title);
    }, "Show diagram code");
    toolbar.append(title, toggle, enlarge);
    pre.replaceWith(figure);
    pre.hidden = true;
    figure.append(toolbar, canvas, pre);
  }

  function showError(pre, error) {
    const notice = document.createElement("div");
    notice.className = "mermaid-error";
    notice.setAttribute("role", "status");
    const title = document.createElement("strong");
    title.textContent = "Couldn’t render Mermaid diagram";
    const detail = String(error?.message || error).split("\n")[0].slice(0, 280);
    notice.append(title, document.createTextNode(detail));
    pre.before(notice);
  }

  window.renderDiagrams = async article => {
    const blocks = article.querySelectorAll('pre > code[class~="language-mermaid" i]');
    if (!blocks.length) return;
    library ??= loadMermaid();
    for (const code of blocks) {
      // Opening another file or refreshing replaces the original code nodes.
      if (!code.isConnected) return;
      const pre = code.parentElement;
      try {
        const engine = await library;
        if (!code.isConnected) return;
        const { svg } = await engine.render("leafmark-" + (++nextID), code.textContent);
        if (code.isConnected) showDiagram(pre, svg);
      } catch (error) {
        if (code.isConnected) showError(pre, error);
      }
    }
  };
})();
