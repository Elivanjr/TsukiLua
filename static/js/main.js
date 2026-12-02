(() => {
  const typeSelect = document.querySelector('form.media-form select[name="media_type"]');
  const subtypeSelect = document.querySelector('form.media-form select[name="subtype"]');
  if (typeSelect && subtypeSelect) {
    let subtypes = {};
    try { subtypes = JSON.parse(document.body.dataset.subtypes || "{}"); } catch (_) { subtypes = {}; }
    const refill = () => {
      const selected = subtypeSelect.value;
      const options = subtypes[typeSelect.value] || {};
      subtypeSelect.replaceChildren(new Option("Nenhum", ""));
      Object.keys(options).sort().forEach((code) => {
        const option = new Option(options[code], code);
        option.selected = code === selected;
        subtypeSelect.add(option);
      });
      if (!options[selected]) subtypeSelect.value = "";
    };
    typeSelect.addEventListener("change", refill);
  }
})();
