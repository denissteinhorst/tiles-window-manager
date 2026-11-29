// Intentionally minimal. Bootstrap handles interactions (accordion, navbar).
// Enhancement: hide scroll cue after user starts scrolling.
document.addEventListener("DOMContentLoaded", () => {
  const storageKey = "tileswm-theme";
  const root = document.documentElement;
  const themeToggle = document.getElementById("themeToggle");
  const themeLabel = themeToggle?.querySelector(".theme-label");
  const prefersDark = window.matchMedia("(prefers-color-scheme: dark)");

  // Keep --nav-height in sync with actual header height
  const headerEl = document.querySelector("header");
  const setNavHeight = () => {
    if (!headerEl) return;
    const h = headerEl.offsetHeight;
    if (h > 0) {
      root.style.setProperty("--nav-height", `${h}px`);
    }
  };
  setNavHeight();
  window.addEventListener("resize", setNavHeight);
  // Also update when Bootstrap collapse (mobile menu) opens/closes
  const navCollapse = document.getElementById("navMain");
  if (navCollapse) {
    navCollapse.addEventListener("shown.bs.collapse", setNavHeight);
    navCollapse.addEventListener("hidden.bs.collapse", setNavHeight);
    navCollapse.addEventListener("transitionend", setNavHeight);
  }

  const getStoredTheme = () => {
    try {
      const saved = localStorage.getItem(storageKey);
      return saved === "dark" || saved === "light" ? saved : null;
    } catch (error) {
      return null;
    }
  };

  let userPreference = getStoredTheme();

  const resolveTheme = () =>
    userPreference ?? (prefersDark.matches ? "dark" : "light");

  const applyTheme = (theme) => {
    const prefersAuto = !userPreference;
    root.setAttribute("data-theme", theme);
    if (themeToggle) {
      themeToggle.dataset.theme = theme;
      themeToggle.dataset.state = prefersAuto ? "auto" : "manual";
      themeToggle.setAttribute(
        "aria-label",
        `Switch to ${theme === "dark" ? "light" : "dark"} mode`
      );
      themeToggle.setAttribute(
        "aria-pressed",
        prefersAuto ? "mixed" : theme === "dark" ? "true" : "false"
      );
    }
    if (!themeToggle) return;
  };

  let currentTheme = resolveTheme();
  applyTheme(currentTheme);

  const handleSystemChange = (event) => {
    if (userPreference) return;
    currentTheme = event.matches ? "dark" : "light";
    applyTheme(currentTheme);
  };

  if (typeof prefersDark.addEventListener === "function") {
    prefersDark.addEventListener("change", handleSystemChange);
  } else if (typeof prefersDark.addListener === "function") {
    prefersDark.addListener(handleSystemChange);
  }

  themeToggle?.addEventListener("click", (event) => {
    if (event.altKey || event.metaKey || event.ctrlKey) {
      userPreference = null;
      currentTheme = resolveTheme();
      try {
        localStorage.removeItem(storageKey);
      } catch (error) {
        /* localStorage might be unavailable (private mode) */
      }
      applyTheme(currentTheme);
      return;
    }
    currentTheme = currentTheme === "dark" ? "light" : "dark";
    userPreference = currentTheme;
    try {
      localStorage.setItem(storageKey, currentTheme);
    } catch (error) {
      /* localStorage might be unavailable (private mode) */
    }
    applyTheme(currentTheme);
  });

  const onScroll = () => {
    if (window.scrollY > 8) {
      document.body.classList.add("scrolled");
    } else {
      document.body.classList.remove("scrolled");
    }
  };
  onScroll();
  window.addEventListener("scroll", onScroll, { passive: true });

  // Initialize AOS (Animate On Scroll)
  // Respect reduced motion, and set gentle defaults
  const reduceMotion = window.matchMedia(
    "(prefers-reduced-motion: reduce)"
  ).matches;
  if (typeof AOS !== "undefined") {
    AOS.init({
      // Global settings
      disable: reduceMotion ? true : false,
      startEvent: "DOMContentLoaded",
      offset: 80, // trigger a bit earlier so cards don't feel late
      duration: 700, // slightly shorter for snappier feel
      easing: "ease-out-cubic",
      delay: 0,
      once: true, // animate only once
      mirror: false,
      anchorPlacement: "top-bottom",
    });
  }
  // Recompute AOS positions when nav height/layout changes due to collapse
  const refreshAOS = () => {
    if (typeof AOS !== "undefined" && AOS.refreshHard) {
      AOS.refreshHard();
    }
  };
  window.addEventListener("resize", () => {
    // Debounced-ish refresh after layout changes
    clearTimeout(window.__aosRaf);
    window.__aosRaf = setTimeout(refreshAOS, 150);
  });
  if (navCollapse) {
    navCollapse.addEventListener("shown.bs.collapse", refreshAOS);
    navCollapse.addEventListener("hidden.bs.collapse", refreshAOS);
    navCollapse.addEventListener("transitionend", refreshAOS);
  }

  // Scroll-based media section scaling
  const mediaSection = document.querySelector(".hero-media-section");
  if (mediaSection) {
    const heroVisual = document.querySelector(".hero-visual");
    let maxScaleReached = 0.75; // Track the maximum scale achieved

    const handleMediaScroll = () => {
      if (window.innerWidth < 768) {
        maxScaleReached = 1;
        mediaSection.style.transform = "";
        if (heroVisual) {
          heroVisual.style.filter = "";
          heroVisual.style.opacity = "";
        }
        return;
      }

      if (maxScaleReached === 1) {
        maxScaleReached = 0.75;
      }

      const rect = mediaSection.getBoundingClientRect();
      const viewportHeight = window.innerHeight;
      const viewportMiddle = viewportHeight / 2;
      const elementTop = rect.top;
      const elementHeight = rect.height;
      const elementMiddle = elementTop + elementHeight / 2;

      // Calculate how close viewport middle is to element middle
      // When viewport middle reaches element middle, we're at 100%
      const distanceToMiddle = elementMiddle - viewportMiddle;

      // Start from when element first appears at bottom of viewport
      const maxDistance = viewportHeight;

      // Progress from 0 (element at bottom of viewport) to 1 (viewport middle at element middle)
      const scrollProgress =
        1 - Math.max(0, Math.min(1, distanceToMiddle / maxDistance));

      // Scale from 0.75 to 1.2
      const minScale = 0.75;
      const maxScale = 1.2;
      const currentScale = minScale + scrollProgress * (maxScale - minScale);

      // Update max scale reached (only increases, never decreases when scrolling down)
      if (currentScale > maxScaleReached) {
        maxScaleReached = currentScale;
      }

      // If scrolling back up (viewport middle above element middle), allow shrinking
      if (viewportMiddle < elementMiddle) {
        maxScaleReached = currentScale;
      }

      mediaSection.style.transform = `scale(${maxScaleReached})`;

      // Sync brightness and saturation with scale progress
      // When scale is at minimum (0.75), brightness at 60%, saturation at 70%, opacity at 80%
      // When scale is at maximum (1.2), brightness at 100%, saturation at 100%, opacity at 100%
      if (heroVisual) {
        const minBrightness = 0.2;
        const maxBrightness = 1.0;
        const minSaturation = 0.2;
        const maxSaturation = 1.0;
        const minOpacity = 0.2;
        const maxOpacity = 1.0;

        const brightness =
          minBrightness + scrollProgress * (maxBrightness - minBrightness);
        const saturation =
          minSaturation + scrollProgress * (maxSaturation - minSaturation);
        const opacity = minOpacity + scrollProgress * (maxOpacity - minOpacity);

        heroVisual.style.filter = `brightness(${brightness}) saturate(${saturation})`;
        heroVisual.style.opacity = opacity;
      }
    };

    handleMediaScroll();
    window.addEventListener("scroll", handleMediaScroll, { passive: true });
    window.addEventListener("resize", handleMediaScroll, { passive: true });
  }

  // FAQ accordion behavior - only one item open at a time
  const faqItems = document.querySelectorAll(".faq-item");
  faqItems.forEach((item) => {
    item.addEventListener("toggle", (e) => {
      if (item.open) {
        // Close all other FAQ items when this one opens
        faqItems.forEach((otherItem) => {
          if (otherItem !== item && otherItem.open) {
            otherItem.open = false;
          }
        });
      }
    });
  });

  // App Store hover easter egg - DISABLED (download is now available)
  /*
  const messages = [
    "Soon Available",
    "Stay Patient",
    "Still Cooking",
    "You're Really Eager Huh?",
    "Nope Still Not Done",
    "Imagine, I'm Coding It Rn",
    "Dude... 😂",
    "it'll be worth the wait",
    "Promise.",
    "Any Day Now",
    "Almost There",
    "Aaaaand...",
    "Still in Progress",
    "C'mon already",
    "Why So Impatient?",
    "Good Things Take Time",
    "Thanks for Waiting ❤️",
    "Hope you had a little laugh 😜",
  ];

  let messageIndex = 0;

  const appStoreWrappers = document.querySelectorAll(".app-store-link-wrapper");
  appStoreWrappers.forEach((wrapper) => {
    const overlay = wrapper.querySelector(".app-store-overlay span");
    const badge = wrapper.querySelector(".app-store-badge");
    if (!overlay || !badge) return;

    // Store original width
    const originalWidth = badge.offsetWidth;

    wrapper.addEventListener("mouseenter", () => {
      overlay.textContent = messages[messageIndex];
      messageIndex = (messageIndex + 1) % messages.length;

      // Measure text width and adjust wrapper if needed
      const textWidth = overlay.offsetWidth;
      const requiredWidth = Math.max(originalWidth, textWidth + 20); // 20px padding
      wrapper.style.minWidth = `${requiredWidth}px`;
    });

    wrapper.addEventListener("mouseleave", () => {
      // Reset to original width when not hovering
      wrapper.style.minWidth = `${originalWidth}px`;
    });
  });
  */

  // Scroll spy for navigation active state
  const sections = document.querySelectorAll("section[id]");
  const navLinks = document.querySelectorAll(".navbar .nav-link");
  const downloadButton = document.querySelector(
    '.navbar .btn[href="#download"]'
  );

  const updateActiveNav = () => {
    const scrollPosition = window.scrollY + 100; // Offset for header height

    let activeSection = null;

    // Determine which section is currently active
    sections.forEach((section) => {
      const sectionTop = section.offsetTop;
      const sectionHeight = section.offsetHeight;
      const sectionId = section.getAttribute("id");

      if (
        scrollPosition >= sectionTop &&
        scrollPosition < sectionTop + sectionHeight
      ) {
        activeSection = sectionId;
      }
    });

    // Clear all active states
    navLinks.forEach((link) => link.classList.remove("active"));
    if (downloadButton) {
      downloadButton.classList.remove("active");
    }

    // Apply active state based on the current section
    if (activeSection === "download") {
      // Special case: activate the download button
      if (downloadButton) {
        downloadButton.classList.add("active");
      }
    } else if (activeSection) {
      // Normal section: activate the corresponding nav link
      const activeLink = document.querySelector(
        `.navbar .nav-link[href="#${activeSection}"]`
      );
      if (activeLink) {
        activeLink.classList.add("active");
      }
    }
  };

  // Run on scroll and on load
  updateActiveNav();
  window.addEventListener("scroll", updateActiveNav, { passive: true });

  // Translation card flip trigger
  const translationTrigger = document.querySelector(".translation-trigger");
  const flipCardElement = document.querySelector(".feature-card--flip");
  const flipCard = document.querySelector(
    ".feature-card--flip .feature-card-inner"
  );

  if (translationTrigger && flipCard && flipCardElement) {
    // Click on trigger to flip the card
    translationTrigger.addEventListener("click", (e) => {
      e.preventDefault();
      flipCard.style.transform = "rotateY(180deg)";
    });

    // When mouse leaves the card area, flip back
    flipCardElement.addEventListener("mouseleave", () => {
      flipCard.style.transform = "rotateY(0deg)";
    });
  }

  const homebrewTrigger = document.querySelector("[data-homebrew-trigger]");
  const homebrewModalEl = document.getElementById("homebrewModal");

  if (homebrewTrigger && homebrewModalEl && window.bootstrap?.Modal) {
    const homebrewCommand =
      homebrewModalEl.getAttribute("data-homebrew-command") ||
      "brew install --cask denissteinhorst/tap/tileswm";
    const homebrewModal =
      window.bootstrap.Modal.getOrCreateInstance(homebrewModalEl);
    const copyButton = homebrewModalEl.querySelector("[data-homebrew-copy]");
    const copyCloseButton = homebrewModalEl.querySelector(
      "[data-homebrew-copy-close]"
    );
    const cancelButton = homebrewModalEl.querySelector(
      "[data-homebrew-cancel]"
    );
    const feedbackEl = homebrewModalEl.querySelector(
      "[data-homebrew-feedback]"
    );

    const clearFeedback = () => {
      if (!feedbackEl) return;
      feedbackEl.textContent = "";
      feedbackEl.classList.remove("text-success", "text-danger");
    };

    const showFeedback = (message, isError = false) => {
      if (!feedbackEl) return;
      feedbackEl.textContent = message;
      feedbackEl.classList.toggle("text-success", !isError);
      feedbackEl.classList.toggle("text-danger", isError);
    };

    const copyCommand = async () => {
      const text = homebrewCommand;
      if (!text) {
        showFeedback("Nothing to copy.", true);
        return false;
      }

      if (navigator.clipboard?.writeText) {
        try {
          await navigator.clipboard.writeText(text);
          showFeedback("Command copied to clipboard.");
          return true;
        } catch (error) {
          /* fallback below */
        }
      }

      try {
        const tempArea = document.createElement("textarea");
        tempArea.value = text;
        tempArea.setAttribute("readonly", "");
        tempArea.style.position = "absolute";
        tempArea.style.left = "-9999px";
        document.body.appendChild(tempArea);
        tempArea.select();
        const successful = document.execCommand("copy");
        document.body.removeChild(tempArea);
        if (successful) {
          showFeedback("Command copied to clipboard.");
          return true;
        }
      } catch (error) {
        /* ignore and show error below */
      }

      showFeedback("Copy failed. Please copy manually.", true);
      return false;
    };

    homebrewTrigger.addEventListener("click", (event) => {
      event.preventDefault();
      clearFeedback();
      homebrewModal.show();
    });

    cancelButton?.addEventListener("click", () => {
      homebrewModal.hide();
    });

    copyButton?.addEventListener("click", () => {
      copyCommand();
    });

    copyCloseButton?.addEventListener("click", async () => {
      const success = await copyCommand();
      if (success) {
        homebrewModal.hide();
      }
    });

    homebrewModalEl.addEventListener("hidden.bs.modal", () => {
      clearFeedback();
    });
  }

  const defaultDownloadUrl =
    "https://github.com/denissteinhorst/tiles-window-manager/releases/download/v1.0.0/tiles-window-manager-v1.0.0.zip";
  const downloadModalEl = document.getElementById("downloadModal");
  const downloadCountdownEl = document.getElementById("downloadCountdown");
  const downloadStatusEl = document.getElementById("downloadStatusText");
  const downloadDirectLink = document.getElementById("downloadDirectLink");
  const downloadTriggers = document.querySelectorAll("[data-download-modal]");

  let downloadInterval = null;
  let downloadTimeout = null;
  let activeDownloadUrl = defaultDownloadUrl;

  const resetDownloadState = () => {
    if (downloadInterval) {
      clearInterval(downloadInterval);
      downloadInterval = null;
    }
    if (downloadTimeout) {
      clearTimeout(downloadTimeout);
      downloadTimeout = null;
    }
    if (downloadStatusEl) {
      downloadStatusEl.textContent =
        "tiles-window-manager-v1.0.0.zip should begin downloading momentarily.";
    }
  };

  const triggerDownload = () => {
    if (!activeDownloadUrl) return;
    const tempLink = document.createElement("a");
    tempLink.href = activeDownloadUrl;
    tempLink.setAttribute("download", "");
    document.body.appendChild(tempLink);
    tempLink.click();
    tempLink.remove();
    if (downloadStatusEl) {
      downloadStatusEl.textContent = "Download started.";
    }
  };

  const beginDownloadFlow = (url) => {
    if (!downloadModalEl || !window.bootstrap?.Modal) {
      window.location.href = url;
      return;
    }

    activeDownloadUrl = url || defaultDownloadUrl;
    if (downloadDirectLink) {
      downloadDirectLink.href = activeDownloadUrl;
    }

    const modalInstance =
      window.bootstrap.Modal.getOrCreateInstance(downloadModalEl);
    modalInstance.show();

    resetDownloadState();

    // Trigger download immediately
    triggerDownload();
  };

  downloadTriggers.forEach((trigger) => {
    trigger.addEventListener("click", (event) => {
      event.preventDefault();
      const url =
        trigger.getAttribute("data-download-url") || defaultDownloadUrl;
      beginDownloadFlow(url);
    });
  });

  if (downloadModalEl) {
    downloadModalEl.addEventListener("hidden.bs.modal", () => {
      resetDownloadState();
    });
  }
});
