/* Extend Debian's PDF.js viewer with live reload and SyncTeX navigation. */
(() => {
  const app = window.PDFViewerApplication;
  let version = null;
  let lastFocusId = 0;
  let reloading = false;
  let pendingVersion = null;
  const darkModeKey = "n-latex-preview-dark-pdf";
  const darkModeCookie = "n_latex_preview_dark_pdf";

  function preferredDarkMode() {
    // Cookies are shared across localhost ports; localStorage is not.
    const cookie = document.cookie.split("; ").find((part) =>
      part.startsWith(`${darkModeCookie}=`));
    if (cookie) {
      const saved = cookie.slice(darkModeCookie.length + 1) !== "false";
      try {
        localStorage.setItem(darkModeKey, String(saved));
      } catch (_error) {
        // Browser storage may be unavailable in private sessions.
      }
      return saved;
    }
    try {
      return localStorage.getItem(darkModeKey) !== "false";
    } catch (_error) {
      return true;
    }
  }

  let darkMode = preferredDarkMode();
  document.documentElement.classList.toggle("preview-dark-pdf", darkMode);

  function applyDarkMode(button) {
    document.documentElement.classList.toggle("preview-dark-pdf", darkMode);
    button.setAttribute("aria-pressed", String(darkMode));
    button.textContent = darkMode ? "Dark: On" : "Dark: Off";
  }

  function continuousView() {
    // PDF.js uses 0 for vertical scrolling and for no page spreads.
    app.pdfViewer.scrollMode = 0;
    app.pdfViewer.spreadMode = 0;
  }

  function readingPosition() {
    const viewer = app.pdfViewer;
    const container = app.appConfig.mainContainer;
    const page = viewer.currentPageNumber || 1;
    const pageView = viewer.getPageView(page - 1);
    return {
      page,
      scale: viewer.currentScaleValue || "page-width",
      fraction: pageView?.div
        ? (container.scrollTop - pageView.div.offsetTop) / Math.max(pageView.div.clientHeight, 1)
        : 0,
      left: container.scrollLeft,
    };
  }

  async function reloadPdf(nextVersion) {
    if (reloading) {
      pendingVersion = nextVersion;
      return;
    }
    reloading = true;
    const position = app.pdfDocument ? readingPosition() : null;
    const documentReady = new Promise((resolve) => {
      app.eventBus._on("documentinit", resolve, { once: true });
    });

    try {
      await app.open(`/document.pdf?v=${encodeURIComponent(nextVersion)}`);
      await documentReady;
      if (position) {
        const viewer = app.pdfViewer;
        viewer.currentScaleValue = position.scale;
        const page = Math.min(position.page, viewer.pagesCount);
        viewer.currentPageNumber = page;
        requestAnimationFrame(() => {
          const pageView = viewer.getPageView(page - 1);
          const container = app.appConfig.mainContainer;
          if (pageView?.div) {
            container.scrollTop = pageView.div.offsetTop + position.fraction * pageView.div.clientHeight;
          }
          container.scrollLeft = position.left;
        });
      } else {
        app.pdfViewer.currentScaleValue = "page-width";
      }
      version = nextVersion;
    } catch (error) {
      console.warn("LaTeX preview reload failed; retrying:", error);
    } finally {
      reloading = false;
      if (pendingVersion && pendingVersion !== version) {
        const next = pendingVersion;
        pendingVersion = null;
        reloadPdf(next);
      }
    }
  }

  function forwardSearch(focus) {
    if (!focus || focus.id <= lastFocusId || !app.pdfDocument) return;
    lastFocusId = focus.id;
    const viewer = app.pdfViewer;
    const page = Math.min(focus.page, viewer.pagesCount);
    const pageView = viewer.getPageView(page - 1);
    if (!pageView?.pdfPage) return;
    const height = pageView.pdfPage.view[3] - pageView.pdfPage.view[1];
    viewer.scrollPageIntoView({
      pageNumber: page,
      destArray: [null, { name: "XYZ" }, focus.x, height - focus.y, null],
      ignoreDestinationZoom: true,
    });
  }

  async function poll() {
    try {
      const response = await fetch("/state", { cache: "no-store" });
      if (!response.ok) return;
      const state = await response.json();
      if (state.version && state.version !== version) {
        await reloadPdf(state.version);
      }
      forwardSearch(state.focus);
    } catch (_error) {
      // The editor owns the local server; a closed editor ends the preview.
    }
  }

  document.addEventListener("click", async (event) => {
    if (!event.altKey) return;
    const pageElement = event.target.closest(".page[data-page-number]");
    if (!pageElement) return;
    event.preventDefault();
    event.stopPropagation();
    const page = Number(pageElement.dataset.pageNumber);
    const pageView = app.pdfViewer.getPageView(page - 1);
    if (!pageView?.viewport || !pageView.pdfPage) return;
    const bounds = pageElement.getBoundingClientRect();
    const [x, bottomY] = pageView.viewport.convertToPdfPoint(
      event.clientX - bounds.left,
      event.clientY - bounds.top,
    );
    const y = pageView.pdfPage.view[3] - bottomY;
    await fetch("/inverse", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ page, x, y }),
    });
  }, true);

  app.initializedPromise.then(() => {
    app.eventBus._on("documentinit", continuousView);
    app.eventBus._on("pagesloaded", continuousView);
    continuousView();

    const darkToggle = document.createElement("button");
    darkToggle.id = "previewDarkToggle";
    darkToggle.type = "button";
    darkToggle.title = "Toggle dark PDF page colors";
    darkToggle.setAttribute("aria-label", "Toggle dark PDF page colors");
    applyDarkMode(darkToggle);
    darkToggle.addEventListener("click", () => {
      darkMode = !darkMode;
      applyDarkMode(darkToggle);
      try {
        localStorage.setItem(darkModeKey, String(darkMode));
      } catch (_error) {
        // The toggle still works when browser storage is unavailable.
      }
      document.cookie = `${darkModeCookie}=${darkMode}; Max-Age=31536000; Path=/web; SameSite=Lax`;
    });
    document.getElementById("toolbarViewerRight")?.prepend(darkToggle);

    const hint = document.createElement("span");
    hint.id = "previewSyncHint";
    hint.textContent = "Alt+click PDF → source";
    hint.style.cssText = "float:right;padding:8px 12px;font:12px sans-serif;opacity:.7";
    document.getElementById("toolbarViewerRight")?.prepend(hint);
    poll();
    setInterval(poll, 1000);
  });
})();
