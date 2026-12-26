import { useEffect, useRef, useState } from "react";
import { Link } from "react-router-dom";
import { photos } from "../data/gallery.js";

export default function ScrollReel() {
  const reelRef = useRef(null);
  const [active, setActive] = useState(0);
  const [reduceMotion, setReduceMotion] = useState(false);

  useEffect(() => {
    const reel = reelRef.current;
    if (!reel) return undefined;
    const reduce = window.matchMedia("(prefers-reduced-motion: reduce)");

    const update = () => {
      const reduced = reduce.matches;
      setReduceMotion(reduced);
      if (reduced) {
        reel.style.setProperty("--reel", "0");
        setActive(0);
        return;
      }
      const rect = reel.getBoundingClientRect();
      const total = Math.max(1, reel.offsetHeight - window.innerHeight);
      const passed = Math.min(total, Math.max(0, -rect.top));
      const progress = passed / total;
      reel.style.setProperty("--reel", progress.toFixed(4));
      const index = Math.min(photos.length - 1, Math.round(progress * (photos.length - 1)));
      setActive(index);
    };

    update();
    window.addEventListener("scroll", update, { passive: true });
    window.addEventListener("resize", update);
    reduce.addEventListener("change", update);
    return () => {
      window.removeEventListener("scroll", update);
      window.removeEventListener("resize", update);
      reduce.removeEventListener("change", update);
    };
  }, []);

  const photo = photos[active];

  return (
    <section
      id="wallpapers"
      className={reduceMotion ? "reel reel-static" : "reel"}
      ref={reelRef}
      aria-labelledby="reel-title"
    >
      <div className="reel-pin">
        <div className="wrap reel-copy">
          <h2 id="reel-title">Nepal, turned by the scroll.</h2>
          <p className="lede">
            These are the photographs in the NPL wallpaper pack. Scroll to bring each one forward.
          </p>
        </div>
        <div className="reel-stage">
          {photos.map((item, index) => {
            const offset = index - active;
            return (
              <figure
                className={index === active ? "reel-card is-active" : "reel-card"}
                key={item.src}
                style={{
                  "--offset": offset,
                  opacity: Math.abs(offset) > 2 ? 0 : undefined,
                }}
                aria-hidden={index === active ? undefined : true}
              >
                <img src={item.src} alt={index === active ? item.alt : ""} />
              </figure>
            );
          })}
        </div>
        <div className="wrap reel-caption">
          <p>
            <strong>{photo.caption}</strong> {photo.credit}
          </p>
          <Link to="/gallery">Open the gallery</Link>
        </div>
      </div>
    </section>
  );
}
