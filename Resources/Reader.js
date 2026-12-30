(() => {
  "use strict";
  const send = message => window.webkit.messageHandlers.reader.postMessage(message);
  const md = window.markdownit({ html: false, linkify: true });
  const $ = selector => document.querySelector(selector);
  const article = $("article"), source = $("#source");
  let headings = [], nodes = [], current = -1, revision = 0, raw = false;
  let layoutScheduled = false;

  // Assign a private URL to local images. The native handler checks the path
  // against this document's directory before returning any image bytes.
  md.renderer.rules.image = (tokens, i, options, env, renderer) => {
    const token = tokens[i];
    const alt = renderer.renderInlineAsText(token.children, options, env);
    const src = token.attrGet("src");
    const escape = md.utils.escapeHtml;
    if (/^https:\/\//i.test(src)) {
      return '<button type="button" class="load" data-url="' + escape(src) +
        '" title="' + escape(src) + '">Load remote image · ' + escape(alt || "HTTPS") + '</button>';
    }
    const url = "leafmark-image://file/" + revision + "/" + encodeURIComponent(src);
    return '<img src="' + escape(url) + '" alt="' + escape(alt) + '">';
  };

  function prepareMarkdown(text, diagram) {
    const env = {};
    const tokens = diagram ? [] : md.parse(text, env);
    const lines = [];
    for (const token of tokens) {
      if (token.type === "heading_open") lines.push(token.map[0]);
    }
    if (diagram) {
      const pre = document.createElement("pre");
      const code = document.createElement("code");
      code.className = "language-mermaid";
      code.textContent = text;
      pre.append(code);
      article.replaceChildren(pre);
    } else {
      article.innerHTML = md.renderer.render(tokens, md.options, env);
    }
    const words = (article.textContent.match(/[\p{L}\p{N}]+(?:['’\-][\p{L}\p{N}]+)*/gu) || []).length;
    if (!text.trim()) article.innerHTML = '<p class="empty">This document is empty.</p>';

    const used = new Set();
    nodes = [...article.querySelectorAll("h1,h2,h3,h4,h5,h6")];
    headings = nodes.map((h, i) => {
      const title = h.textContent.trim() || h.querySelector("img")?.alt || "Untitled";
      const slug = title.toLowerCase().replace(/[^\p{L}\p{N}\p{M}\s_-]/gu, "").replace(/\s/g, "-");
      let id = slug || "section", suffix = 1;
      while (used.has(id)) id = slug + "-" + suffix++;
      used.add(id);
      h.dataset.anchor = id;
      return { title, id, level: Number(h.tagName[1]), line: lines[i] };
    });
    article.querySelectorAll("li").forEach(li => {
      const start = li.firstElementChild?.tagName === "P" ? li.firstElementChild : li;
      const node = start.firstChild;
      if (!node || node.nodeType !== Node.TEXT_NODE) return;
      const match = /^\[([ xX])\]\s+/.exec(node.data);
      if (!match) return;
      li.classList.add("task");
      const check = document.createElement("input");
      check.type = "checkbox";
      check.checked = match[1] !== " ";
      check.tabIndex = -1;
      check.setAttribute("aria-disabled", "true");
      check.onclick = e => e.preventDefault();
      node.deleteData(0, match[0].length);
      start.prepend(check);
    });
    article.querySelectorAll("table").forEach(table => {
      const wrap = document.createElement("div");
      wrap.className = "table-scroll";
      table.replaceWith(wrap);
      wrap.appendChild(table);
    });
    article.querySelectorAll("pre").forEach(pre => {
      const button = document.createElement("button");
      button.className = "copy";
      button.textContent = "Copy";
      button.onclick = () => {
        send({ copy: pre.querySelector("code").textContent });
        button.textContent = "Copied";
        setTimeout(() => button.textContent = "Copy", 1500);
      };
      pre.appendChild(button);
    });
    window.renderDiagrams(article);
    return words;
  }

  article.addEventListener("error", event => {
    if (event.target.tagName !== "IMG") return;
    const message = document.createElement("span");
    message.className = "missing";
    message.textContent = event.target.alt || "Image unavailable";
    event.target.replaceWith(message);
  }, true);

  article.addEventListener("click", event => {
    const load = event.target.closest(".load");
    if (load) {
      event.preventDefault();
      const image = document.createElement("img");
      image.alt = load.textContent.substring(20);
      image.referrerPolicy = "no-referrer";
      load.replaceWith(image);
      image.src = load.dataset.url;
      return;
    }
    const link = event.target.closest("a");
    if (!link) return;
    event.preventDefault();
    const href = link.getAttribute("href");
    if (href.startsWith("#")) jump(href.slice(1));
    else send({ link: href, revision });
  });

  function jump(anchor) {
    let id = anchor;
    try { id = decodeURIComponent(anchor); } catch {}
    if (!id) { window.scrollTo(0, 0); return; }
    const i = headings.findIndex(h => h.id === id || h.id === id.toLowerCase());
    if (i !== -1) window.jumpToHeading(i);
  }

  function updateCurrent() {
    layoutScheduled = false;
    if (!nodes.length) return;
    let index = 0, end = nodes.length;
    while (index + 1 < end) {
      const middle = Math.floor((index + end) / 2);
      if (nodes[middle].getBoundingClientRect().top > 50) end = middle;
      else index = middle;
    }
    if (window.scrollY > 0 && Math.ceil(window.scrollY + innerHeight) >= document.documentElement.scrollHeight)
      index = nodes.length - 1;
    if (index === current) return;
    current = index;
    send({ current, revision });
  }
  function scheduleUpdate() {
    if (!layoutScheduled) requestAnimationFrame(updateCurrent);
    layoutScheduled = true;
  }
  addEventListener("scroll", scheduleUpdate, { passive: true });
  new ResizeObserver(scheduleUpdate).observe(document.body);

  window.jumpToHeading = index => {
    if (index === 0 && headings[0]?.line === 0) window.scrollTo(0, 0);
    else nodes[index]?.scrollIntoView({ block: "start" });
    scheduleUpdate();
  };

  window.setReaderStyle = (font, zoom) => {
    document.body.className = font;
    document.documentElement.style.setProperty("--reader-zoom", zoom / 100);
    document.documentElement.style.fontSize = (17 * zoom / 100) + "px";
  };

  window.renderDocument = (text, number, preserve, anchor, sourceMode, diagram) => {
    revision = number;
    current = -1;
    const oldY = preserve ? window.scrollY : 0;
    source.replaceChildren();
    const words = prepareMarkdown(text, diagram);
    window.setMode(text, sourceMode);
    window.scrollTo(0, oldY);
    if (anchor) jump(anchor);
    send({ headings, words, revision });
    scheduleUpdate();
  };

  window.setMode = (text, showSource) => {
    document.querySelector("dialog[open]")?.close();
    const progress = window.scrollY / Math.max(1, document.documentElement.scrollHeight - innerHeight);
    raw = showSource;
    current = -1;
    article.hidden = raw;
    source.hidden = !raw;
    if (raw) {
      source.replaceChildren();
      const lines = text.split("\n");
      let from = 0;
      nodes = headings.map(h => {
        source.append(lines.slice(from, h.line).join("\n") + (h.line > from ? "\n" : ""));
        from = h.line;
        const mark = document.createElement("span");
        source.append(mark);
        return mark;
      });
      source.append(lines.slice(from).join("\n"));
    } else {
      nodes = [...article.querySelectorAll("h1,h2,h3,h4,h5,h6")];
    }
    window.scrollTo(0, progress * (document.documentElement.scrollHeight - innerHeight));
    scheduleUpdate();
  };
})();
