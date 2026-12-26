import { useEffect, useState } from "react";
import { NavLink, Outlet, useLocation } from "react-router-dom";

const links = [
  { to: "/", label: "Home", end: true },
  { to: "/features", label: "Features" },
  { to: "/downloads", label: "Downloads" },
  { to: "/changelog", label: "Changelog" },
  { to: "/install", label: "Install" },
  { to: "/gallery", label: "Gallery" },
];

const titles = {
  "/": "NPL ROM · Sagarmatha",
  "/features": "Features · NPL ROM",
  "/downloads": "Downloads · NPL ROM",
  "/changelog": "Changelog · NPL ROM",
  "/install": "Install · NPL ROM",
  "/gallery": "Gallery · NPL ROM",
};

function readTheme() {
  const current = document.documentElement.dataset.theme;
  return current === "light" ? "light" : "dark";
}

export default function Layout() {
  const [open, setOpen] = useState(false);
  const [theme, setTheme] = useState(readTheme);
  const [progress, setProgress] = useState(0);
  const location = useLocation();

  useEffect(() => {
    setOpen(false);
    document.title = titles[location.pathname] || "NPL ROM";
    if (location.hash) {
      const target = document.getElementById(location.hash.slice(1));
      if (target) {
        target.scrollIntoView();
        return;
      }
    }
    window.scrollTo(0, 0);
  }, [location.pathname, location.hash]);

  useEffect(() => {
    document.documentElement.dataset.theme = theme;
    try {
      localStorage.setItem("npl_theme", theme);
    } catch {
      // Storage can be blocked. The page still switches for this visit.
    }
  }, [theme]);

  useEffect(() => {
    const update = () => {
      const max = document.documentElement.scrollHeight - window.innerHeight;
      setProgress(max > 0 ? Math.min(1, Math.max(0, window.scrollY / max)) : 0);
    };
    update();
    window.addEventListener("scroll", update, { passive: true });
    window.addEventListener("resize", update);
    return () => {
      window.removeEventListener("scroll", update);
      window.removeEventListener("resize", update);
    };
  }, [location.pathname]);

  return (
    <>
      <a className="skip" href="#content">
        Skip to content
      </a>
      <div className="scroll-progress" aria-hidden="true">
        <span style={{ transform: `scaleX(${progress})` }} />
      </div>
      <div className="flag-bar" />
      <header className="site-header">
        <div className="wrap nav">
          <NavLink className="brand" to="/">
            <img className="mark" src="/assets/mark.svg" alt="" />
            <span>
              NPL ROM
              <small>Sagarmatha</small>
            </span>
          </NavLink>
          <nav id="site-nav" className={open ? "nav-links open" : "nav-links"}>
            {links.map((link) => (
              <NavLink key={link.to} to={link.to} end={link.end}>
                {link.label}
              </NavLink>
            ))}
          </nav>
          <div className="nav-tools">
            <button
              className="theme-btn"
              type="button"
              onClick={() => setTheme((value) => (value === "dark" ? "light" : "dark"))}
            >
              {theme === "dark" ? "Light" : "Dark"}
            </button>
            <button
              className="menu-btn"
              type="button"
              aria-expanded={open}
              aria-controls="site-nav"
              onClick={() => setOpen((value) => !value)}
            >
              {open ? "Close" : "Menu"}
            </button>
          </div>
        </div>
      </header>
      <div id="content">
        <Outlet />
      </div>
      <footer className="site-footer">
        <div className="wrap footer-grid">
          <span>NPL ROM · Sagarmatha · Cosine, Nitesh</span>
          <span>Photos from the ROM wallpaper pack. Credits are on the gallery.</span>
        </div>
      </footer>
    </>
  );
}
