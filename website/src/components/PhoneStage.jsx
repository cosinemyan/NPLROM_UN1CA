import { useEffect, useRef } from "react";
import downloads from "../data/downloads.json";

export default function PhoneStage() {
  const stageRef = useRef(null);
  const current = downloads.current;

  useEffect(() => {
    const stage = stageRef.current;
    if (!stage) return undefined;
    const reduce = window.matchMedia("(prefers-reduced-motion: reduce)");

    const update = () => {
      if (reduce.matches) {
        stage.style.setProperty("--scroll", "0");
        return;
      }
      const rect = stage.getBoundingClientRect();
      const travel = Math.max(1, rect.height);
      const progress = Math.min(1, Math.max(0, -rect.top / travel));
      stage.style.setProperty("--scroll", progress.toFixed(3));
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

  return (
    <div className="phone-stage" ref={stageRef}>
      <div className="phone-canvas">
        <div className="phone-shift phone-back">
          <div className="phone-tilt phone-tilt-back">
            <PhoneFrame
              src="/assets/img/gokyo_lake.webp"
              alt="Gokyo Lake wallpaper behind the NPL ROM lock screen"
              current={current}
            />
          </div>
        </div>
        <div className="phone-shift phone-front">
          <div className="phone-tilt phone-tilt-front">
            <PhoneFrame
              src="/assets/img/sagarmatha_everest_zone.webp"
              alt="Sagarmatha wallpaper behind the NPL ROM lock screen"
              current={current}
            />
          </div>
        </div>
      </div>
      <p className="phone-note">
        Composed previews. NPL ROM branding is drawn over wallpapers from the pack. These are not
        captures from a phone.
      </p>
    </div>
  );
}

function PhoneFrame({ src, alt, current }) {
  return (
    <div className="phone-frame">
      <div className="phone-screen">
        <img src={src} alt={alt} />
        <div className="phone-lock">
          <div className="phone-lock-top">
            <img className="phone-mark" src="/assets/mark.svg" alt="" />
            <span>NPL ROM</span>
          </div>
          <div className="phone-lock-bottom">
            <p className="phone-name">NPL ROM</p>
            <p className="phone-code">{current.codename}</p>
            <p className="phone-line">{current.version}</p>
            <p className="phone-line">{current.platform}</p>
          </div>
        </div>
      </div>
    </div>
  );
}
