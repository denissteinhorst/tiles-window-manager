/**
 * Scroll Companion Component
 * Provides scroll-to-top and theme switching functionality
 */

(function () {
  "use strict";

  // State management
  let ticking = false;
  const storageKey = "tileswm-theme";

  // Get DOM elements
  const scrollCompanion = document.getElementById("scrollCompanion");
  const scrollButton = scrollCompanion?.querySelector(
    ".scroll-companion__button"
  );
  const themeToggleButton = document.getElementById("companionThemeToggle");
  const companionInner = scrollCompanion?.querySelector(
    ".scroll-companion__inner"
  );

  /**
   * Scroll to top functionality
   */
  const scrollToTop = () => {
    // Use instant scroll for guides page, smooth for others
    const isGuidesPage =
      document.documentElement.classList.contains("guides-page");
    const scrollBehavior = isGuidesPage ? "auto" : "smooth";

    // On guides page, scroll to center the tour navigation grid
    if (isGuidesPage) {
      const tourNavigation = document.getElementById("tour-navigation");
      if (tourNavigation) {
        const rect = tourNavigation.getBoundingClientRect();
        const absoluteTop = rect.top + window.pageYOffset;
        const middle = absoluteTop - window.innerHeight / 2 + rect.height / 2;

        window.scrollTo({ top: middle, behavior: scrollBehavior });

        // Remove hash from URL
        if (window.location.hash) {
          history.replaceState(null, null, window.location.pathname);
        }
        return;
      }
    }

    // Default behavior: scroll to top
    window.scrollTo({ top: 0, behavior: scrollBehavior });

    // Remove hash from URL
    if (window.location.hash) {
      history.replaceState(null, null, window.location.pathname);
    }

    // Focus navigation section after scroll completes
    setTimeout(() => {
      const navigationSection = document.getElementById("navigation-section");
      if (navigationSection) {
        navigationSection.focus();
      }
    }, 500);
  };

  /**
   * Update scroll state and visibility of components
   */
  const updateScrollState = () => {
    if (!ticking) {
      requestAnimationFrame(() => {
        const scrollY = window.scrollY || window.pageYOffset;
        const windowHeight = window.innerHeight;

        // Show/hide scroll companion
        if (scrollCompanion) {
          if (scrollY > windowHeight / 4) {
            scrollCompanion.classList.add("starting");
          } else {
            scrollCompanion.classList.remove("starting");
          }

          // Activate expanded state
          if (companionInner) {
            if (scrollY > windowHeight / 4.2) {
              companionInner.classList.add("active");
            } else {
              companionInner.classList.remove("active");
            }
          }
        }

        ticking = false;
      });
      ticking = true;
    }
  };

  /**
   * Get stored theme preference
   */
  const getStoredTheme = () => {
    try {
      const saved = localStorage.getItem(storageKey);
      return saved === "dark" || saved === "light" ? saved : null;
    } catch (error) {
      return null;
    }
  };

  /**
   * Toggle theme functionality
   */
  const toggleTheme = (event) => {
    const root = document.documentElement;
    const currentTheme = root.getAttribute("data-theme") || "light";
    const newTheme = currentTheme === "dark" ? "light" : "dark";

    // Handle reset to auto (system preference) with modifier keys
    if (event && (event.altKey || event.metaKey || event.ctrlKey)) {
      const prefersDark = window.matchMedia("(prefers-color-scheme: dark)");
      const systemTheme = prefersDark.matches ? "dark" : "light";
      root.setAttribute("data-theme", systemTheme);
      try {
        localStorage.removeItem(storageKey);
      } catch (error) {
        // localStorage might be unavailable
      }
      return;
    }

    // Regular theme toggle
    root.setAttribute("data-theme", newTheme);
    try {
      localStorage.setItem(storageKey, newTheme);
    } catch (error) {
      // localStorage might be unavailable
    }

    // Update aria-label
    if (themeToggleButton) {
      themeToggleButton.setAttribute(
        "aria-label",
        `Switch to ${newTheme === "dark" ? "light" : "dark"} mode`
      );
    }

    // Dispatch custom event for other components
    window.dispatchEvent(
      new CustomEvent("themechange", { detail: { theme: newTheme } })
    );
  };

  /**
   * Initialize scroll companion
   */
  const init = () => {
    // Set up scroll event listener
    window.addEventListener("scroll", updateScrollState, { passive: true });
    updateScrollState();

    // Set up scroll to top button
    if (scrollButton) {
      scrollButton.addEventListener("click", scrollToTop);
      scrollButton.addEventListener("keydown", (e) => {
        if (e.key === "Enter" || e.key === " ") {
          e.preventDefault();
          scrollToTop();
        }
      });
    }

    // Set up theme toggle button
    if (themeToggleButton) {
      themeToggleButton.addEventListener("click", toggleTheme);

      // Set initial aria-label
      const root = document.documentElement;
      const currentTheme = root.getAttribute("data-theme") || "light";
      themeToggleButton.setAttribute(
        "aria-label",
        `Switch to ${currentTheme === "dark" ? "light" : "dark"} mode`
      );
    }

    // Listen for theme changes from other sources
    window.addEventListener("themechange", (e) => {
      if (themeToggleButton && e.detail?.theme) {
        themeToggleButton.setAttribute(
          "aria-label",
          `Switch to ${e.detail.theme === "dark" ? "light" : "dark"} mode`
        );
      }
    });
  };

  // Initialize when DOM is ready
  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", init);
  } else {
    init();
  }

  // Clean up on page unload
  window.addEventListener("beforeunload", () => {
    window.removeEventListener("scroll", updateScrollState);
  });
})();
