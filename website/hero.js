/**
 * Hero Animation - Vanilla JS port from Nuxt/Vue
 * 1:1 implementation of the text animation effect
 */

(function () {
  "use strict";

  // Configuration matching the Nuxt component call
  const CONFIG = {
    headlineText: "The Window Manager built around You.",
    mark: "around You.",
    stringToMove: "Window Manager",
    animationSpeed: 1.2,
  };

  // Register GSAP plugin
  gsap.registerPlugin(MotionPathPlugin);

  // Animation timing constants
  const TIMING = {
    CURSOR_FADE: CONFIG.animationSpeed * 0.3,
    CURSOR_MOVE: CONFIG.animationSpeed * 0.4,
    CURSOR_CLICK: CONFIG.animationSpeed * 0.2,
    ELEMENT_MOVE: CONFIG.animationSpeed * 0.6,
    INDICATOR_FADE: CONFIG.animationSpeed * 0.2,
    ELEMENT_PAUSE: CONFIG.animationSpeed * 0.1,
    SEQUENCE_DELAY: 0.1,
    START_DELAY: CONFIG.animationSpeed * 1.4,
    CLEANUP_DELAY: CONFIG.animationSpeed * 4.0,
  };

  // Animation state
  let isAnimating = false;
  let animatedElements = [];
  let placeholderElements = [];
  let mediaSlotElement = null;
  let cursorElement = null;
  let headlineZoomScale = 1; // track effective zoom applied to H1
  // Track active timeline and floating container so we can finalize on user scroll
  let _currentTimeline = null;
  let _currentFloatingContainer = null;
  let _userInterrupted = false;

  /**
   * Split headline text into parts based on mark
   */
  function formatHeadlineParts(headlineText, mark) {
    if (mark && headlineText.includes(mark)) {
      const parts = headlineText.split(mark);
      return {
        prefix: parts[0],
        highlight: mark,
        suffix: parts[1] || "",
      };
    }
    return {
      prefix: "",
      highlight: "",
      suffix: headlineText,
    };
  }

  /**
   * Process text content and identify strings to animate
   */
  function processText(text, stringToMove) {
    if (!stringToMove?.trim()) {
      return { segments: [{ type: "text", content: text }], animatedWords: [] };
    }

    const segments = [];
    const animatedWords = [];

    // Find all matches
    const regex = new RegExp(`\\b${stringToMove}\\b`, "gi");
    const matches = [];
    let match;

    while ((match = regex.exec(text)) !== null) {
      matches.push({
        index: match.index,
        length: match[0].length,
        originalString: stringToMove,
        displayString: stringToMove,
        type: "string-to-move",
      });
    }

    matches.sort((a, b) => a.index - b.index);

    // Process matches
    let lastIndex = 0;
    for (const m of matches) {
      // Text before match
      if (m.index > lastIndex) {
        segments.push({
          type: "text",
          content: text.substring(lastIndex, m.index),
        });
      }

      // Add placeholder and animated word
      segments.push({
        type: "placeholder",
        content: m.originalString,
        originalWord: m.originalString,
        wordType: "placeholder",
      });

      segments.push({
        type: "animatedWord",
        content: m.displayString,
        originalWord: m.originalString,
        wordType: "string-to-move",
      });

      animatedWords.push({
        originalWord: m.originalString,
        displayWord: m.displayString,
        wordType: "string-to-move",
      });

      lastIndex = m.index + m.length;
    }

    // Text after last match
    if (lastIndex < text.length) {
      segments.push({ type: "text", content: text.substring(lastIndex) });
    }

    return { segments, animatedWords };
  }

  /**
   * Get word styles based on segment type
   */
  function getWordStyles(segment) {
    if (segment.wordType === "placeholder") {
      return `
        visibility: hidden;
        display: inline-block;
        position: static;
        width: auto;
        box-sizing: border-box;
        font-weight: 700;
      `;
    }
    return "";
  }

  /**
   * Render the headline with segments
   */
  function renderHeadline() {
    const headlineEl = document.getElementById("heroHeadline");
    if (!headlineEl) return;

    const parts = formatHeadlineParts(CONFIG.headlineText, CONFIG.mark);
    const processed = processText(parts.prefix || "", CONFIG.stringToMove);

    let html = "";

    // Render prefix segments
    if (parts.prefix) {
      html += '<span class="prefix-container">';
      for (const segment of processed.segments) {
        if (segment.type === "text") {
          html += segment.content;
        } else {
          const styles = getWordStyles(segment);
          html += `<span class="word-container animated-word"
                        data-original="${segment.originalWord || ""}"
                        data-word-type="${segment.wordType || ""}"
                        style="${styles}">
                    ${segment.content}
                  </span>`;
        }
      }
      html += "</span>";
    }

    // Render highlight (circled text)
    if (parts.highlight) {
      html += `<br><span class="highlight-circle">
                ${parts.highlight}
              </span>`;
    }

    headlineEl.innerHTML = html;
  }

  /**
   * Set up DOM elements for animation
   */
  function setupElements() {
    // Query DOM elements
    animatedElements = Array.from(
      document.querySelectorAll(
        '.animated-word[data-word-type="string-to-move"]'
      )
    );

    placeholderElements = Array.from(
      document.querySelectorAll('.animated-word[data-word-type="placeholder"]')
    );

    mediaSlotElement = document.querySelector(".media-slot");
    cursorElement = document.querySelector(".animation-cursor");

    // Create floating container if elements exist
    if (animatedElements.length > 0) {
      createFloatingContainer();
    }
  }

  /**
   * Create and position floating container
   */
  function createFloatingContainer() {
    const elements = animatedElements;
    const container = document.createElement("div");
    container.className = "floating-string-container";
    Object.assign(container.style, {
      position: "fixed",
      top: "0",
      left: "0",
      visibility: "hidden",
      pointerEvents: "none",
      width: "auto",
    });

    // Clone first element
    const clone = elements[0].cloneNode(true);
    container.appendChild(clone);

    // Append to main element for accessibility (landmark containment)
    const mainElement = document.querySelector("main");
    if (mainElement) {
      mainElement.appendChild(container);
    } else {
      document.body.appendChild(container);
    }

    // Position container
    const headlineEl = document.querySelector(".headline-text");
    if (headlineEl) {
      const rect = headlineEl.getBoundingClientRect();
      gsap.set(container, {
        position: "fixed",
        top: rect.top - 40,
        left: rect.left,
        fontSize: "calc(0.8em + 2px)",
        opacity: 1,
        zIndex: 100,
        visibility: "visible",
        willChange: "transform",
      });
    }

    // Hide original elements
    elements.forEach((el) => {
      gsap.set(el, { opacity: 0, display: "none" });
    });

    // Store container
    animatedElements.push(container);
  }

  /**
   * Set up cursor animation
   */
  function setupCursorAnimation(timeline, cursor, container) {
    const rect = container.getBoundingClientRect();
    const offset = 12; // Half cursor size

    // Initial position
    gsap.set(cursor, {
      position: "fixed",
      width: "24px",
      height: "24px",
      zIndex: 999,
      opacity: 0,
      display: "block",
      top: rect.top + rect.height / 2 - offset + "px",
      left: rect.right + 100 + "px",
      pointerEvents: "none",
      transform: "none",
    });

    // Animation sequence
    timeline
      .to(cursor, {
        opacity: 1,
        duration: TIMING.CURSOR_FADE,
        ease: "power1.inOut",
      })
      .to(cursor, {
        left: rect.left + rect.width / 2 - offset + "px",
        top: rect.top + rect.height / 2 - offset + "px",
        duration: TIMING.CURSOR_MOVE,
        ease: "power2.out",
      })
      .to(cursor, {
        scale: 0.85,
        top: "+=3",
        duration: TIMING.CURSOR_CLICK,
        ease: "power1.in",
      });
  }

  /**
   * Animate placeholder replacement
   */
  function animatePlaceholderReplacement(
    timeline,
    placeholder,
    targetEl,
    container,
    cursor,
    index
  ) {
    const placeholderRect = placeholder.getBoundingClientRect();
    const containerRect = container.getBoundingClientRect();

    // Create indicator
    const indicator = document.createElement("div");
    gsap.set(indicator, {
      position: "absolute",
      display: "inline-block",
      width: placeholderRect.width,
      height: placeholderRect.height,
      top: placeholderRect.top,
      left: placeholderRect.left,
      backgroundColor: "rgba(0, 100, 255, 0.3)",
      border: "2px solid rgba(0, 100, 255, 0.8)",
      zIndex: 50,
      opacity: 0,
      className: "highlight-indicator",
    });
    document.body.appendChild(indicator);

    // Calculate motion path
    const startPoint = { x: 0, y: 0 };

    const endPoint = {
      x:
        placeholderRect.left + placeholderRect.width * 0.2 - containerRect.left,
      y:
        placeholderRect.top +
        placeholderRect.height / 2 -
        (containerRect.top + containerRect.height / 2),
    };

    const controlPoint = {
      x: (startPoint.x + endPoint.x) / 2,
      y: Math.min(startPoint.y, endPoint.y) - 5,
    };

    const path = `M ${startPoint.x},${startPoint.y} Q ${controlPoint.x},${controlPoint.y} ${endPoint.x},${endPoint.y}`;

    // Create movement timeline
    const moveTimeline = gsap.timeline();
    moveTimeline.to(container, {
      motionPath: {
        path,
        autoRotate: false,
        alignOrigin: [0.5, 0.5],
      },
      duration: TIMING.ELEMENT_MOVE,
      ease: "power2.inOut",
      onUpdate: () => {
        // Update cursor position
        const rect = container.getBoundingClientRect();
        gsap.set(cursor, {
          left: rect.left + rect.width / 2 - 12 + "px",
          top: rect.top + rect.height / 2 - 12 + "px",
        });
      },
    });

    // Add to master timeline
    const start = TIMING.START_DELAY + index * TIMING.SEQUENCE_DELAY;

    timeline.add(moveTimeline, start);

    // Show indicator
    timeline.to(
      indicator,
      {
        opacity: 0.7,
        duration: TIMING.INDICATOR_FADE,
      },
      start + CONFIG.animationSpeed * 0.4
    );

    // Pause at target
    timeline.to(
      container,
      {
        duration: TIMING.ELEMENT_PAUSE,
      },
      start + CONFIG.animationSpeed * 0.6
    );

    // Fade indicator
    timeline.to(
      indicator,
      {
        opacity: 0,
        duration: TIMING.INDICATOR_FADE,
        onComplete: () => indicator.remove(),
      },
      start + CONFIG.animationSpeed * 0.6
    );

    // Replace element
    timeline.add(() => {
      // Get source element
      const source = container.querySelector(".word-container");

      if (source && targetEl) {
        // Create replacement element
        const newEl = document.createElement("span");
        newEl.className = "word-container animated-word";
        newEl.textContent = targetEl.textContent;

        // Copy attributes
        Array.from(source.attributes).forEach((attr) => {
          if (attr.name !== "style") {
            newEl.setAttribute(attr.name, attr.value);
          }
        });

        // Set data attribute
        newEl.setAttribute("data-word-type", "string-to-move");

        // Replace in DOM
        targetEl.parentNode?.replaceChild(newEl, targetEl);
      }

      // Hide placeholder and container
      gsap.set([placeholder, container], {
        opacity: 0,
        display: "none",
      });
    }, start + CONFIG.animationSpeed * 0.65);
  }

  /**
   * Add cursor exit animation
   */
  function addCursorExit(timeline, cursor, placeholderCount) {
    const exitStart =
      TIMING.START_DELAY +
      (placeholderCount - 1) * TIMING.SEQUENCE_DELAY +
      CONFIG.animationSpeed * 0.8;

    if (mediaSlotElement) {
      const mediaRect = mediaSlotElement.getBoundingClientRect();
      const offset = cursor.offsetHeight / 2;

      // Release click
      timeline.to(
        cursor,
        {
          scale: 1,
          y: "-=3",
          duration: TIMING.CURSOR_CLICK,
          ease: "power1.out",
        },
        exitStart
      );

      // Move to exit
      timeline.to(
        cursor,
        {
          duration: TIMING.CURSOR_MOVE,
          x: mediaRect.right + 50,
          y: mediaRect.top + mediaRect.height / 2 - offset,
          ease: "power2.inOut",
        },
        exitStart + TIMING.CURSOR_CLICK
      );

      // Fade out
      timeline.to(
        cursor,
        {
          opacity: 0,
          duration: TIMING.CURSOR_FADE,
          ease: "power2.in",
        },
        exitStart + TIMING.CURSOR_CLICK + TIMING.CURSOR_MOVE
      );
    } else {
      // Simple fade out
      timeline.to(
        cursor,
        {
          opacity: 0,
          duration: TIMING.CURSOR_FADE,
        },
        exitStart
      );
    }
  }

  /**
   * Main animation sequence
   */
  function animateString() {
    if (isAnimating || animatedElements.length === 0 || !cursorElement) return;

    isAnimating = true;

    // Get elements
    const container = animatedElements[animatedElements.length - 1];
    const stringEls = animatedElements.slice(0, -1);
    const placeholders = placeholderElements;
    const cursor = cursorElement;

    // Create master timeline
    const timeline = gsap.timeline();
    // expose timeline and container so we can control/complete it from user input
    _currentTimeline = timeline;

    // Setup cursor animation
    setupCursorAnimation(timeline, cursor, container);

    // Animate each placeholder replacement
    placeholders.forEach((placeholder, i) => {
      if (i >= stringEls.length) return;

      const stringEl = stringEls[i];
      animatePlaceholderReplacement(
        timeline,
        placeholder,
        stringEl,
        container,
        cursor,
        i
      );
    });

    // Exit animation for cursor
    addCursorExit(timeline, cursor, placeholders.length);

    // Cleanup
    timeline.set(
      container,
      {
        onComplete: () => {
          try {
            container.remove();
          } catch (e) {}
          isAnimating = false;
          _currentTimeline = null;
          _currentFloatingContainer = null;
          // Run a dedupe pass to ensure no duplicate moved words remain
          try {
            dedupeAnimatedWordDuplicates();
          } catch (e) {}
        },
      },
      TIMING.CLEANUP_DELAY
    );

    // remember floating container for finalize
    _currentFloatingContainer = container;
  }

  /**
   * Force the animation to its final state immediately.
   * This will complete the timeline, restore DOM elements and remove the floating container/cursor.
   */
  function finalizeAnimationOnUserInteraction() {
    if (_userInterrupted) return; // only run once
    _userInterrupted = true;

    // If there's an active timeline, fast-forward it to the end
    try {
      if (_currentTimeline) {
        // try to progress then kill to ensure no further motion updates
        if (typeof _currentTimeline.progress === "function") {
          _currentTimeline.progress(1);
        }
        if (typeof _currentTimeline.kill === "function") {
          _currentTimeline.kill();
        }
        _currentTimeline = null;
      }
    } catch (e) {
      // ignore errors when timeline already killed
    }

    // Restore any placeholders and make sure animated words are present in place
    try {
      // Show all placeholder elements (they were hidden during animation)
      placeholderElements.forEach((ph) => {
        if (ph && ph.style) {
          ph.style.visibility = "hidden"; // keep hidden placeholder as original code intended
          ph.style.opacity = "0";
          ph.style.display = "none";
        }
      });

      // Replace each placeholder with a final element using its original data
      const placeholders = Array.from(
        document.querySelectorAll(
          '.animated-word[data-word-type="placeholder"]'
        )
      );
      placeholders.forEach((targetEl) => {
        try {
          const original =
            targetEl.getAttribute("data-original") ||
            targetEl.textContent ||
            "";
          const newEl = document.createElement("span");
          newEl.className = "word-container animated-word";
          newEl.textContent = original;
          newEl.setAttribute("data-word-type", "string-to-move");
          targetEl.parentNode?.replaceChild(newEl, targetEl);
        } catch (e) {
          // ignore per-element failures
        }
      });

      // Hide/remove floating container and any moving parts (indicators)
      if (_currentFloatingContainer) {
        try {
          // hide children and container immediately
          _currentFloatingContainer.style.display = "none";
          Array.from(_currentFloatingContainer.children || []).forEach((c) => {
            if (c.style) c.style.display = "none";
          });
          if (_currentFloatingContainer.parentNode) {
            _currentFloatingContainer.parentNode.removeChild(
              _currentFloatingContainer
            );
          }
        } catch (e) {}
        _currentFloatingContainer = null;
      }

      // Remove any highlight indicators that might be floating
      try {
        const indicators = Array.from(
          document.querySelectorAll(".highlight-indicator")
        );
        indicators.forEach((ind) => ind.parentNode?.removeChild(ind));
      } catch (e) {}
    } catch (e) {
      // swallow errors - we tried best-effort DOM repair
    }

    // Hide cursor if present
    if (cursorElement) {
      try {
        gsap.set(cursorElement, { opacity: 0, display: "none" });
      } catch (e) {}
    }

    // Additionally ensure any remaining DOM nodes matching known moving classes are removed
    try {
      const cursors = Array.from(
        document.querySelectorAll(".animation-cursor")
      );
      cursors.forEach((c) => {
        try {
          if (c.style) c.style.display = "none";
          c.parentNode?.removeChild(c);
        } catch (e) {}
      });
    } catch (e) {}

    try {
      const floaters = Array.from(
        document.querySelectorAll(".floating-string-container")
      );
      floaters.forEach((f) => {
        try {
          if (f.style) f.style.display = "none";
          f.parentNode?.removeChild(f);
        } catch (e) {}
      });
    } catch (e) {}

    // Clear trackers
    isAnimating = false;
    _currentTimeline = null;
    _currentFloatingContainer = null;
    // Ensure duplicates are cleaned up after forced finalization
    try {
      dedupeAnimatedWordDuplicates();
    } catch (e) {}
  }

  /**
   * Remove duplicate adjacent .word-container.animated-word elements so only one remains per parent.
   * Keeps the first visible/string-to-move element and removes extra ones.
   */
  function dedupeAnimatedWordDuplicates() {
    const nodes = Array.from(
      document.querySelectorAll(".word-container.animated-word")
    );
    const grouped = new Map();
    nodes.forEach((n) => {
      const parent = n.parentNode || document;
      const key = parent; // group by parent node reference
      if (!grouped.has(key)) grouped.set(key, []);
      grouped.get(key).push(n);
    });

    grouped.forEach((children) => {
      if (children.length <= 1) return;
      // Prefer to keep a visible element (display !== 'none' and opacity != 0) or data-word-type === 'string-to-move'
      let keeper = children.find((c) => {
        const style = c.style || {};
        const hidden =
          style.display === "none" ||
          style.visibility === "hidden" ||
          style.opacity === "0";
        return !hidden && c.getAttribute("data-word-type") === "string-to-move";
      });
      if (!keeper) {
        keeper = children.find((c) => {
          const style = c.style || {};
          return !(
            style.display === "none" ||
            style.visibility === "hidden" ||
            style.opacity === "0"
          );
        });
      }
      if (!keeper) keeper = children[0];

      children.forEach((c) => {
        if (c === keeper) return;
        try {
          c.parentNode?.removeChild(c);
        } catch (e) {}
      });
    });
  }

  // One-time event handler to finalize animation on user scroll/interaction
  function onFirstUserScroll() {
    finalizeAnimationOnUserInteraction();
    // remove listeners after first trigger
    window.removeEventListener("wheel", onFirstUserScroll, { passive: true });
    window.removeEventListener("touchstart", onFirstUserScroll, {
      passive: true,
    });
    window.removeEventListener("scroll", onFirstUserScroll, { passive: true });
  }

  // Attach listeners early so any user interaction jumps the animation
  window.addEventListener("wheel", onFirstUserScroll, { passive: true });
  window.addEventListener("touchstart", onFirstUserScroll, { passive: true });
  window.addEventListener("scroll", onFirstUserScroll, { passive: true });

  /**
   * Initialize animation
   */
  function initializeAnimation() {
    if (CONFIG.stringToMove?.trim()) {
      setupElements();

      if (animatedElements.length > 0) {
        setTimeout(animateString, 800);
      }
    }
  }

  /**
   * Main initialization
   */
  function init() {
    // Render the headline
    renderHeadline();

    // Apply dynamic zoom for smaller viewports before measuring for animation
    applyHeadlineZoom();
    // Ensure type hierarchy after zoom
    enforceHeroTypeHierarchy();

    // Re-apply once fonts are fully loaded to account for metric changes
    if (document.fonts && document.fonts.ready) {
      document.fonts.ready.then(() => {
        if (!isAnimating) {
          applyHeadlineZoom();
          enforceHeroTypeHierarchy();
        }
      });
    }

    // Wait for next frame to ensure DOM is ready
    requestAnimationFrame(() => {
      initializeAnimation();
    });
  }

  /**
   * Dynamically scale the entire H1 using CSS zoom so it fits smaller viewports
   * without affecting the internal animation sequence measurements.
   * - Only scales below desktop widths (>= 1200px stays at 1)
   * - Leaves a small horizontal padding so text doesn't touch edges
   */
  function applyHeadlineZoom() {
    const headline = document.getElementById("heroHeadline");
    if (!headline) return;

    // Reset zoom before measuring natural size
    headline.style.zoom = "1";
    // Remove transform fallback if previously set
    headline.style.removeProperty("transform");
    headlineZoomScale = 1;

    const vw = window.innerWidth || document.documentElement.clientWidth;
    const DESKTOP_MIN = 1200; // don't scale from desktop or above
    if (vw >= DESKTOP_MIN) {
      headlineZoomScale = 1;
      return; // keep end-size on desktop
    }

    // Determine available width within the headline section
    const container =
      headline.closest(".hero-headline-section") || headline.parentElement;
    const containerWidth = container ? container.clientWidth : vw;

    // Keep a little free space left and right
    const horizontalGutter = vw < 576 ? 24 : 32; // px on each side
    const targetWidth = Math.max(0, containerWidth - horizontalGutter * 2);

    // Measure how wide the headline wants to be at end-size
    const contentWidth = headline.scrollWidth;
    if (!contentWidth || !targetWidth) return;

    // Compute scale, clamp to [0.1, 1]
    let scale = targetWidth / contentWidth;
    scale = Math.min(1, Math.max(0.1, scale));

    // Prefer CSS zoom (affects layout metrics, good for our rect-based animations)
    const supportsZoom =
      typeof CSS !== "undefined" && CSS.supports && CSS.supports("zoom", "1");
    if (supportsZoom) {
      headline.style.zoom = String(scale);
      headlineZoomScale = scale;
    } else {
      // Fallback for browsers without zoom (e.g., Firefox)
      headline.style.transform = `scale(${scale})`;
      headline.style.transformOrigin = "center top";
      headlineZoomScale = scale;
    }
  }

  // Debounced resize handler to re-apply zoom when not animating
  let zoomRaf = 0;
  function onResize() {
    if (isAnimating) return; // avoid disrupting running sequence
    if (zoomRaf) cancelAnimationFrame(zoomRaf);
    zoomRaf = requestAnimationFrame(() => {
      applyHeadlineZoom();
      enforceHeroTypeHierarchy();
    });
  }

  /**
   * Keep visual hierarchy: H1 (headline) >= Subheadline > Lead
   * We only reduce subheadline/lead if needed; never upscale beyond their natural size.
   */
  function enforceHeroTypeHierarchy() {
    const container = document.querySelector(".hero-headline-section");
    if (!container) return;

    const h1 = document.getElementById("heroHeadline");
    const sub = container.querySelector(".gradient-text");
    const lead = container.querySelector(".lead");
    if (!h1) return;

    // Clear previous overrides to measure natural sizes per viewport
    if (sub) sub.style.fontSize = "";
    if (lead) lead.style.fontSize = "";

    const h1Px = parseFloat(getComputedStyle(h1).fontSize) || 0;
    const subPx = sub ? parseFloat(getComputedStyle(sub).fontSize) || 0 : 0;
    const leadPx = lead ? parseFloat(getComputedStyle(lead).fontSize) || 0 : 0;

    const effectiveH1 = h1Px * (headlineZoomScale || 1);
    const EPS = 1; // minimal px gap to preserve visual hierarchy

    // Ensure subheadline is strictly smaller than H1
    if (sub && subPx >= effectiveH1 - EPS) {
      const targetSub = Math.max(10, Math.floor(effectiveH1 - EPS));
      sub.style.fontSize = `${targetSub}px`;
    }

    // Recompute sub after possible change
    const currentSubPx = sub
      ? parseFloat(getComputedStyle(sub).fontSize) || 0
      : 0;

    // Ensure lead is strictly smaller than subheadline
    if (lead && currentSubPx > 0) {
      const leadNow = parseFloat(getComputedStyle(lead).fontSize) || 0;
      if (leadNow >= currentSubPx - EPS) {
        const targetLead = Math.max(9, Math.floor(currentSubPx - EPS));
        lead.style.fontSize = `${targetLead}px`;
      }
    }
  }

  // Listen to resize and orientation changes
  window.addEventListener("resize", onResize, { passive: true });
  window.addEventListener("orientationchange", onResize, { passive: true });

  // Start when DOM is ready
  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", init);
  } else {
    init();
  }
})();
