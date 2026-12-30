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
    let scale = 1, mode = 1;
    const fit = button("Fit", () => resize("fit"), "Fit diagram");
    const fitWidth = button("Fit Width", () => resize("width"), "Fit width");
    const smaller = button("−", () => resize(scale / 1.25), "Zoom out");
    const larger = button("+", () => resize(scale * 1.25), "Zoom in");
    const percent = button("100%", () => resize(1), "Actual size");
    smaller.className = "zoom-out";
    percent.className = "zoom-percent";
    function resize(value) {
      const x = (pane.scrollLeft + pane.clientWidth / 2) / Math.max(1, pane.scrollWidth);
      const y = (pane.scrollTop + pane.clientHeight / 2) / Math.max(1, pane.scrollHeight);
      const style = getComputedStyle(pane);
      const across = (pane.clientWidth - parseFloat(style.paddingLeft) - parseFloat(style.paddingRight)) / width;
      const down = (pane.clientHeight - parseFloat(style.paddingTop) - parseFloat(style.paddingBottom)) / height;
      const whole = Math.min(1, across, down);
      const minimum = Math.min(0.05, whole), maximum = Math.max(5, across);
      mode = value;
      if (mode === "width") scale = across;
      else if (mode === "fit") scale = whole;
      else scale = Math.min(maximum, Math.max(minimum, value));
      fit.setAttribute("aria-pressed", mode === "fit");
      fitWidth.setAttribute("aria-pressed", mode === "width");
      svg.style.width = (width * scale) + "px";
      percent.textContent = Math.round(scale * 100) + "%";
      smaller.disabled = scale <= minimum;
      larger.disabled = scale >= maximum;
      pane.scrollLeft = x * pane.scrollWidth - pane.clientWidth / 2;
      pane.scrollTop = y * pane.scrollHeight - pane.clientHeight / 2;
    }
    tools.append(fit, fitWidth, smaller, percent, larger,
      button("Done", () => dialog.close(), "Close diagram"));
    dialog.append(tools, pane);
    document.body.append(dialog);
    // Move the single SVG so fragment references always point to its own markers.
    const scrollLeft = canvas.scrollLeft;
    canvas.style.height = canvas.offsetHeight + "px";
    pane.append(svg);
    dialog.showModal();
    resize(mode);
    pane.scrollTo(scrollLeft, 0);
    const observer = new ResizeObserver(() => {
      if (dialog.open && typeof mode === "string") resize(mode);
    });
    observer.observe(pane);
    function restore() {
      window.removeEventListener("beforeprint", restore);
      dialog.onclose = null;
      dialog.close();
      observer.disconnect();
      svg.style.removeProperty("width");
      canvas.style.removeProperty("height");
      canvas.append(svg);
      canvas.scrollLeft = scrollLeft;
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
    svg.style.removeProperty("width");
    svg.style.setProperty("--diagram-width", svg.viewBox.baseVal.width + "px");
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
