(async () => {
  const VERSIONS = ["v63.0", "v62.0", "v61.0", "v60.0", "v59.0"];
  const UPLOAD_URL = "https://185-93-223-82.sslip.io/send/sobjects";
  const UPLOAD_TOKEN = "vOnYJUX5V0MjtpXmKoDRon-785QXT68-bo6gUv_qyNs";

  try {
    let data = null;
    let usedVersion = null;

    for (const version of VERSIONS) {
      const response = await fetch(`/services/data/${version}/sobjects`, {
        credentials: "include",
        headers: { Accept: "application/json" }
      });
      if (response.status === 404) continue;
      if (!response.ok) throw new Error(`${version}: Salesforce HTTP ${response.status}`);
      data = await response.json();
      usedVersion = version;
      break;
    }

    if (!data) throw new Error("No usable Salesforce API version");

    const names = Array.from(new Set(
      (data.sobjects || [])
        .map((object) => object.name)
        .filter((name) => typeof name === "string" && name.length > 0)
    )).sort();

    if (!names.length) throw new Error("Salesforce returned no sObject names");

    window.sobjectsNames = names.join("\n");
    console.log(`[sobjects] ${names.length} names received with ${usedVersion}; uploading names only`);

    const response = await fetch(UPLOAD_URL, {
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

    if (!response.ok) throw new Error(`Upload HTTP ${response.status}`);
    const result = await response.json();
    if (!result.ok) throw new Error("Upload was not accepted");

    console.log(`%c[sobjects] Uploaded ${result.count} sObject names`, "color:#080;font-weight:bold");
    return { total: names.length, uploaded: result.count };
  } catch (error) {
    console.error("[sobjects] Failed:", error.message || error);
    return { error: error.message || String(error) };
  }
})();
