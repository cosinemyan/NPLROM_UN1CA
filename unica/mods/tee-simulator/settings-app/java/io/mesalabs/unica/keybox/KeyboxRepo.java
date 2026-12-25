/* Copyright (c) 2026 Rezoss
 * SPDX-License-Identifier: GPL-3.0-or-later */
package io.mesalabs.unica.keybox;

import org.json.*;
import java.io.*;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.security.cert.X509Certificate;
import java.time.Instant;
import java.time.ZoneOffset;
import java.time.format.DateTimeFormatter;

/**
 * T.A.K.R. community repository (keybox.kowx712.cc). The bot challenge is solved by the user in
 * KeyboxRepoActivity; this class only fetches the one-time download link it hands back, validates
 * the keybox and maps it to its repository id so it can be stored as "TAKR_<id>.xml".
 */
final class KeyboxRepo {
    static final String ORIGIN = "https://keybox.kowx712.cc";
    private static final int MAX_KEYBOX = 64 * 1024;   // repository accepts at most 30 KB uploads
    private static final int MAX_LIST = 512 * 1024;
    private static final int MAX_PAGES = 20;

    private KeyboxRepo() {}

    /** Download, validate, name and store. Runs on the activity worker thread. */
    static JSONObject importFrom(RomStore store, String link) throws Exception {
        URL url = new URL(new URL(ORIGIN + "/"), link);
        if (!"https".equals(url.getProtocol())) throw new IllegalArgumentException("Repository returned a non-HTTPS download link");
        String text = new String(get(url, MAX_KEYBOX), StandardCharsets.UTF_8);
        Keybox key;
        try { key = Keybox.parse(text, false); }
        catch (IllegalArgumentException e) { throw new IllegalArgumentException("Downloaded keybox rejected: " + e.getMessage()); }
        int id;
        try { id = identify(key); } catch (Exception e) { id = -1; }
        String name = id > 0 ? "TAKR_" + id + ".xml"
            : "TAKR_" + DateTimeFormatter.ofPattern("yyyyMMdd-HHmmss").withZone(ZoneOffset.UTC).format(Instant.now()) + ".xml";
        return store.importDownloaded(name, text).put("id", id).put("expired", key.expired);
    }

    /**
     * The repository's download link is an opaque one-time token, so the id is recovered from the
     * public listing: its "nearest_expiry" is the earliest certificate notAfter of that keybox.
     * cert_count breaks ties. Returns -1 when nothing matches.
     */
    static int identify(Keybox key) throws Exception {
        long nearest = Long.MAX_VALUE;
        for (X509Certificate c : key.certificates) nearest = Math.min(nearest, c.getNotAfter().toInstant().getEpochSecond());
        int certs = key.certificates.size(), seen = 0;
        for (int page = 1; page <= MAX_PAGES; page++) {
            JSONObject listing = new JSONObject(new String(get(new URL(ORIGIN + "/api/keyboxes?page=" + page), MAX_LIST), StandardCharsets.UTF_8));
            JSONArray rows = listing.getJSONArray("keyboxes");
            int match = match(rows, nearest, certs);
            if (match > 0) return match;
            seen += rows.length();
            if (rows.length() == 0 || seen >= listing.optInt("total", 0)) break;
        }
        return -1;
    }

    static int match(JSONArray rows, long nearest, int certs) {
        int fallback = -1;
        for (int i = 0; i < rows.length(); i++) {
            JSONObject row = rows.optJSONObject(i);
            int id = row == null ? -1 : row.optInt("id", -1);
            if (id <= 0) continue;
            long expiry;
            try { expiry = Instant.parse(row.optString("nearest_expiry")).getEpochSecond(); } catch (RuntimeException e) { continue; }
            if (expiry != nearest) continue;
            if (row.optInt("cert_count", -1) == certs) return id;
            if (fallback < 0) fallback = id;
        }
        return fallback;
    }

    private static byte[] get(URL url, int limit) throws IOException {
        HttpURLConnection c = (HttpURLConnection) url.openConnection();
        c.setConnectTimeout(15000);
        c.setReadTimeout(20000);
        c.setUseCaches(false);
        c.setInstanceFollowRedirects(true); // HttpURLConnection never follows a protocol change
        c.setRequestProperty("Accept", "application/xml, application/json;q=0.9, */*;q=0.1");
        try {
            int code = c.getResponseCode();
            if (code == 404 || code == 410) throw new IllegalArgumentException("Download link expired or already used; pick the keybox again");
            if (code != 200) throw new IllegalArgumentException("Repository answered HTTP " + code);
            if (!"https".equals(c.getURL().getProtocol())) throw new IllegalArgumentException("Repository redirected off HTTPS");
            try (InputStream in = c.getInputStream()) { return Keybox.read(in, limit); }
        } finally {
            c.disconnect();
        }
    }
}
