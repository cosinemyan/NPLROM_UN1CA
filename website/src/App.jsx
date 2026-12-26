import { Navigate, Route, Routes } from "react-router-dom";
import Layout from "./components/Layout.jsx";
import Home from "./pages/Home.jsx";
import Features from "./pages/Features.jsx";
import Downloads from "./pages/Downloads.jsx";
import Changelog from "./pages/Changelog.jsx";
import Install from "./pages/Install.jsx";
import Gallery from "./pages/Gallery.jsx";

export default function App() {
  return (
    <Routes>
      <Route element={<Layout />}>
        <Route index element={<Home />} />
        <Route path="features" element={<Features />} />
        <Route path="downloads" element={<Downloads />} />
        <Route path="changelog" element={<Changelog />} />
        <Route path="install" element={<Install />} />
        <Route path="gallery" element={<Gallery />} />
        <Route path="*" element={<Navigate to="/" replace />} />
      </Route>
    </Routes>
  );
}
