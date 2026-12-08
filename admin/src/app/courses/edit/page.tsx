"use client";
import { Suspense } from "react";
import { useSearchParams } from "next/navigation";
import CurriculumEditor from "./CurriculumEditor";

export default function EditCoursePage() {
  return (
    <Suspense fallback={<p className="muted">Loading…</p>}>
      <Inner />
    </Suspense>
  );
}

function Inner() {
  const id = useSearchParams().get("id");
  if (!id) return <p className="error">No course selected.</p>;
  return <CurriculumEditor courseId={id} />;
}
