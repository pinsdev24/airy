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

  // Hero: the window settles flat as the page scrolls, and the clouds drift at their own pace.
  const hero = document.querySelector("[data-hero]");
  if (hero && !reduceMotion.matches) {
    let ticking = false;
    const update = () => {
      const travel = Math.max(1, hero.offsetHeight * 0.55);
      const progress = Math.min(1, Math.max(0, window.scrollY / travel));
      hero.style.setProperty("--p", progress.toFixed(4));
      ticking = false;
    };
    window.addEventListener("scroll", () => {
      if (!ticking) {
        ticking = true;
        window.requestAnimationFrame(update);
      }
    }, { passive: true });
    window.addEventListener("resize", update, { passive: true });
    update();
  } else if (hero) {
    hero.style.setProperty("--p", "1");
  }

  // Smart Scan story: the step in the middle of the screen picks the picture.
  const story = document.querySelector("[data-story]");
  if (story && "IntersectionObserver" in window) {
    const steps = Array.from(story.querySelectorAll("[data-step]"));
    const frames = Array.from(story.querySelectorAll("[data-frame]"));
    const dots = Array.from(story.querySelectorAll(".story-dots span"));
    const show = (index) => {
      steps.forEach((step, i) => step.classList.toggle("is-active", i === index));
      frames.forEach((frame) => frame.classList.toggle("is-active", Number(frame.dataset.frame) === index));
      dots.forEach((dot, i) => dot.classList.toggle("is-active", i === index));
    };
    const watch = new IntersectionObserver((entries) => {
      entries.forEach((entry) => {
        if (entry.isIntersecting) show(Number(entry.target.dataset.step));
      });
    }, { rootMargin: "-45% 0px -45% 0px" });
    steps.forEach((step) => watch.observe(step));

    // Fetch every frame once the story is close, so a step never shows an empty window.
    const warm = new IntersectionObserver((entries) => {
      if (!entries.some((entry) => entry.isIntersecting)) return;
      frames.forEach((frame) => { frame.loading = "eager"; });
      warm.disconnect();
    }, { rootMargin: "800px 0px" });
    warm.observe(story);
  }

  // Fade sections in as they arrive.
  const reveals = document.querySelectorAll(".reveal");
  if (!("IntersectionObserver" in window) || reduceMotion.matches) {
    reveals.forEach((element) => element.classList.add("is-visible"));
  } else {
    const observer = new IntersectionObserver((entries) => {
      entries.forEach((entry) => {
        if (!entry.isIntersecting) return;
        entry.target.classList.add("is-visible");
        observer.unobserve(entry.target);
      });
    }, { threshold: 0.12, rootMargin: "0px 0px -6% 0px" });
    reveals.forEach((element) => observer.observe(element));
  }
})();
