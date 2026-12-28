// Lai Keshi — liquid glass interactions
(function () {
  "use strict";

  // Pointer specular highlight inside every glass panel.
  var panels = document.querySelectorAll(".glass");
  panels.forEach(function (panel) {
    panel.addEventListener("pointermove", function (event) {
      var rect = panel.getBoundingClientRect();
      panel.style.setProperty("--mx", ((event.clientX - rect.left) / rect.width * 100).toFixed(1) + "%");
      panel.style.setProperty("--my", ((event.clientY - rect.top) / rect.height * 100).toFixed(1) + "%");
    });
    panel.addEventListener("pointerleave", function () {
      panel.style.setProperty("--mx", "30%");
      panel.style.setProperty("--my", "0%");
    });
  });

  // Lightbox for screenshots.
  var box = document.getElementById("lightbox");
  var boxImg = document.getElementById("lightbox-img");
  var boxCap = document.getElementById("lightbox-cap");
  function closeBox() {
    box.hidden = true;
    boxImg.src = "";
  }
  document.querySelectorAll(".shot").forEach(function (shot) {
    shot.addEventListener("click", function () {
      var img = shot.querySelector("img");
      var cap = shot.querySelector("figcaption");
      boxImg.src = img.currentSrc || img.src;
      boxImg.alt = img.alt;
      boxCap.textContent = cap ? cap.textContent : img.alt;
      box.hidden = false;
    });
  });
  box.addEventListener("click", function (event) {
    if (event.target === box || event.target.id === "lightbox-close") closeBox();
  });
  document.addEventListener("keydown", function (event) {
    if (event.key === "Escape" && !box.hidden) closeBox();
  });

  // Fill file details from download.json (written by tools/build_site.py).
  function faDate(iso) {
    try {
      var d = new Date(iso + "T00:00:00Z");
      return new Intl.DateTimeFormat("fa-IR-u-ca-persian", {
        year: "numeric", month: "long", day: "numeric", timeZone: "UTC"
      }).format(d);
    } catch (e) {
      return iso;
    }
  }
  function faSize(bytes) {
    var mb = bytes / (1024 * 1024);
    return (mb >= 100 ? mb.toFixed(0) : mb.toFixed(1)) + " مگابایت";
  }
  fetch("download.json", { cache: "no-store" })
    .then(function (r) { return r.ok ? r.json() : Promise.reject(); })
    .then(function (info) {
      var size = faSize(info.size);
      var date = faDate(info.date);
      document.getElementById("info-size").textContent = size + " (" + info.size.toLocaleString("fa-IR") + " بایت)";
      document.getElementById("info-date").textContent = date;
      document.getElementById("info-commit").textContent = (info.commit || "main").slice(0, 7);
      document.getElementById("info-sha").textContent = info.sha256 || "—";
      document.getElementById("info-name").textContent = info.name || "Lai-Keshi.zip";
      document.getElementById("stat-size").textContent = size;
      document.getElementById("stat-date").textContent = date;
      document.getElementById("hero-size").textContent = mbOnly(info.size);
    })
    .catch(function () { /* static values stay */ });
  function mbOnly(bytes) {
    return (bytes / (1024 * 1024)).toFixed(1) + " MB";
  }
})();
