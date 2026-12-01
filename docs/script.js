(() => {
  const INSTALL_COMMAND =
    "curl -fsSL https://raw.githubusercontent.com/Jeffrey2081/hyperland-jeff/main/install.sh | bash";

  const copyBtn = document.getElementById("copy-install-btn");
  if (copyBtn) {
    let resetTimer = null;

    const markCopied = () => {
      copyBtn.textContent = "Copied";
      copyBtn.classList.add("copied");
      if (resetTimer) {
        clearTimeout(resetTimer);
      }
      resetTimer = setTimeout(() => {
        copyBtn.textContent = "Copy";
        copyBtn.classList.remove("copied");
      }, 2000);
    };

    copyBtn.addEventListener("click", async () => {
      try {
        if (navigator.clipboard && window.isSecureContext) {
          await navigator.clipboard.writeText(INSTALL_COMMAND);
        } else {
          const fallback = document.createElement("textarea");
          fallback.value = INSTALL_COMMAND;
          fallback.setAttribute("readonly", "");
          fallback.style.position = "fixed";
          fallback.style.opacity = "0";
          document.body.appendChild(fallback);
          fallback.select();
          document.execCommand("copy");
          document.body.removeChild(fallback);
        }
        markCopied();
      } catch {
        copyBtn.textContent = "Copy failed";
      }
    });
  }

  const filterBtns = Array.from(document.querySelectorAll(".filter-btn"));
  const searchInput = document.getElementById("keybind-search");
  const rows = Array.from(document.querySelectorAll("#keybind-rows tr"));
  const emptyMsg = document.getElementById("keybind-empty");

  let activeCategory = "all";

  const applyFilters = () => {
    const query = (searchInput ? searchInput.value : "").trim().toLowerCase();
    let visibleCount = 0;

    for (const row of rows) {
      const cat = row.getAttribute("data-category") || "";
      const text = row.textContent.toLowerCase();
      const matchesCategory = activeCategory === "all" || cat === activeCategory;
      const matchesSearch = !query || text.includes(query);
      const visible = matchesCategory && matchesSearch;

      row.hidden = !visible;
      if (visible) {
        visibleCount += 1;
      }
    }

    if (emptyMsg) {
      emptyMsg.hidden = visibleCount > 0;
    }
  };

  for (const btn of filterBtns) {
    btn.addEventListener("click", () => {
      activeCategory = btn.getAttribute("data-category") || "all";
      for (const item of filterBtns) {
        item.classList.toggle("active", item === btn);
      }
      applyFilters();
    });
  }

  if (searchInput) {
    searchInput.addEventListener("input", applyFilters);
  }
})();
