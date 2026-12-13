// Airy website: small progressive enhancements. The page works without this script.
(() => {
  "use strict";
  const root = document.documentElement;
  root.classList.add("js");
  const reduceMotion = window.matchMedia("(prefers-reduced-motion: reduce)");

  // Frosted navigation once the page scrolls.
  const nav = document.querySelector("[data-nav]");
  if (nav) {
    let ticking = false;
    const update = () => {
      nav.classList.toggle("is-solid", window.scrollY > 12);
      ticking = false;
    };
    window.addEventListener("scroll", () => {
      if (!ticking) {
        ticking = true;
        window.requestAnimationFrame(update);
      }
    }, { passive: true });
    update();
  }

  // Copy buttons: data-copy holds the text, or data-copy-from names an element whose text to copy.
  const announcer = document.querySelector("[data-announcer]");
  const announce = (message) => {
    if (!announcer) return;
    announcer.textContent = "";
    window.setTimeout(() => { announcer.textContent = message; }, 30);
  };
  const fallbackCopy = (text) => {
    const area = document.createElement("textarea");
    area.value = text;
    area.setAttribute("readonly", "");
    area.className = "sr-only";
    document.body.appendChild(area);
    area.select();
    let ok = false;
    try { ok = document.execCommand("copy"); } catch (error) { ok = false; }
    area.remove();
    return ok;
  };
  document.querySelectorAll("[data-copy], [data-copy-from]").forEach((button) => {
    let timer;
    button.addEventListener("click", async () => {
      const source = button.dataset.copyFrom ? document.querySelector(button.dataset.copyFrom) : null;
      const text = (source ? source.textContent : button.dataset.copy || "").trim();
      if (!text) return;
      let ok = false;
      try {
        await navigator.clipboard.writeText(text);
        ok = true;
      } catch (error) {
        ok = fallbackCopy(text);
      }
      if (!ok) {
        announce("Couldn't copy. Select the text and copy it instead.");
        return;
      }
      button.classList.add("is-copied");
      announce("Copied to the clipboard");
      window.clearTimeout(timer);
      timer = window.setTimeout(() => button.classList.remove("is-copied"), 1800);
    });
  });

  // Feature tour tabs, with arrow keys as in the WAI-ARIA tabs pattern.
  document.querySelectorAll("[data-tabs]").forEach((group) => {
    const tabs = Array.from(group.querySelectorAll('[role="tab"]'));
    const panels = tabs.map((tab) => document.getElementById(tab.getAttribute("aria-controls")));

    const select = (index, focus) => {
      tabs.forEach((tab, i) => {
        const on = i === index;
        tab.setAttribute("aria-selected", String(on));
        tab.tabIndex = on ? 0 : -1;
        const panel = panels[i];
        if (!panel) return;
        if (on) {
          const wasHidden = panel.hidden;
          panel.hidden = false;
          if (wasHidden && !reduceMotion.matches) {
            panel.classList.remove("is-entering");
            void panel.offsetWidth; // restart the animation
            panel.classList.add("is-entering");
          }
        } else {
          panel.hidden = true;
          panel.classList.remove("is-entering");
        }
      });
      if (focus) {
        tabs[index].focus();
        tabs[index].scrollIntoView({ block: "nearest", inline: "nearest", behavior: reduceMotion.matches ? "auto" : "smooth" });
      }
    };

    tabs.forEach((tab, index) => {
      tab.addEventListener("click", () => select(index, false));
      tab.addEventListener("keydown", (event) => {
        let next = null;
        if (event.key === "ArrowRight" || event.key === "ArrowDown") next = (index + 1) % tabs.length;
        if (event.key === "ArrowLeft" || event.key === "ArrowUp") next = (index - 1 + tabs.length) % tabs.length;
        if (event.key === "Home") next = 0;
        if (event.key === "End") next = tabs.length - 1;
        if (next === null) return;
        event.preventDefault();
        select(next, true);
      });
    });

    // Fetch the other screenshots once the tour is close, so switching never shows an empty frame.
    if ("IntersectionObserver" in window) {
      const warm = new IntersectionObserver((entries) => {
        if (!entries.some((entry) => entry.isIntersecting)) return;
        group.querySelectorAll('img[loading="lazy"]').forEach((img) => { img.loading = "eager"; });
        warm.disconnect();
      }, { rootMargin: "600px 0px" });
      warm.observe(group);
    }
  });

  // Fade sections in as they arrive.
  const reveals = document.querySelectorAll(".reveal");
  if (!("IntersectionObserver" in window) || reduceMotion.matches) {
    reveals.forEach((element) => element.classList.add("is-in"));
  } else {
    const observer = new IntersectionObserver((entries) => {
      entries.forEach((entry) => {
        if (!entry.isIntersecting) return;
        entry.target.classList.add("is-in");
        observer.unobserve(entry.target);
      });
    }, { threshold: 0.12, rootMargin: "0px 0px -6% 0px" });
    reveals.forEach((element) => observer.observe(element));
  }
})();
