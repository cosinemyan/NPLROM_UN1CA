import { useMemo, useState } from "react";
import changelog from "../data/changelog.json";
import releaseNotes from "../data/release-notes.json";

function NoteList({ title, items }) {
  if (!items.length) return null;
  return (
    <div>
      <h3>{title}</h3>
      <ul>
        {items.map((item) => (
          <li key={item}>{item}</li>
        ))}
      </ul>
    </div>
  );
}

function versionFor(commit) {
  return changelog.versions.find((version) => version.id === commit.version) || changelog.versions[0];
}

export default function Changelog() {
  const [query, setQuery] = useState("");
  const [version, setVersion] = useState("all");

  const rows = useMemo(() => {
    const needle = query.trim().toLowerCase();
    return changelog.commits.filter((commit) => {
      const hay = `${commit.hash} ${commit.date} ${commit.subject}`.toLowerCase();
      return (version === "all" || commit.version === version) && (!needle || hay.includes(needle));
    });
  }, [query, version]);

  return (
    <main className="section">
      <div className="wrap">
        <h1>Changelog</h1>
        <p className="lede">
          This repository has no release tags. The history below starts at the Sagarmatha skin on 17
          August 2026 and lists every commit on the NPL branch, grouped into the One UI 8.5 line and
          the current One UI 9 line.
        </p>

        <section className="release-notes">
          <h2>Since the published build</h2>
          <p className="muted">
            Changes since {releaseNotes.sinceCommit}, the commit in the 22 December S23 OTA. A ZIP
            built with the changelog option carries the same notes.
          </p>
          {releaseNotes.highlights.length ? (
            <NoteList title="Highlights" items={releaseNotes.highlights} />
          ) : null}
          <NoteList title="New" items={releaseNotes.new} />
          <NoteList title="Improved" items={releaseNotes.improved} />
          <NoteList title="Removed" items={releaseNotes.removed} />
          <NoteList title="Updated apps" items={releaseNotes.updatedApps} />
          <NoteList title="Not included" items={releaseNotes.notIncluded} />
        </section>

        <div className="version-list">
          {changelog.versions.map((item) => (
            <article key={item.id}>
              <p className="model">{item.platform}</p>
              <h2>
                {item.name} · {item.codename}
              </h2>
              <p className="muted">
                Base {item.base} · from {item.started} · {item.commits} commits
              </p>
              <p>{item.summary}</p>
            </article>
          ))}
        </div>

        <div className="toolbar">
          <label className="sr-only" htmlFor="changelog-search">
            Search commits
          </label>
          <input
            id="changelog-search"
            type="search"
            placeholder="Search commits, hashes, or dates"
            value={query}
            onChange={(event) => setQuery(event.target.value)}
          />
          <label className="sr-only" htmlFor="changelog-version">
            Version
          </label>
          <select
            id="changelog-version"
            value={version}
            onChange={(event) => setVersion(event.target.value)}
          >
            <option value="all">All versions</option>
            {changelog.versions.map((item) => (
              <option key={item.id} value={item.id}>
                {item.name} · {item.platform.split(" / ")[0]}
              </option>
            ))}
          </select>
        </div>
        <p className="muted" aria-live="polite">
          {rows.length} of {changelog.commits.length} commits
        </p>

        <div className="timeline">
          {rows.length ? (
            rows.map((commit) => {
              const item = versionFor(commit);
              const href = `https://github.com/cosinemyan/NPLROM_UN1CA/commit/${encodeURIComponent(commit.full || commit.hash)}`;
              return (
                <article className="commit" key={commit.full || commit.hash}>
                  <span>{commit.date}</span>
                  <a href={href} target="_blank" rel="noopener">
                    <code>{commit.hash}</code>
                  </a>
                  <span>
                    {commit.subject}
                    <br />
                    <span className="muted">
                      {item.name} · {item.platform}
                    </span>
                  </span>
                </article>
              );
            })
          ) : (
            <p className="muted">No matching commits.</p>
          )}
        </div>

        <p className="follow">
          <a href="https://github.com/cosinemyan/NPLROM_UN1CA/commits/npl-oneui9" target="_blank" rel="noopener">
            Commits on GitHub
          </a>
        </p>
      </div>
    </main>
  );
}
