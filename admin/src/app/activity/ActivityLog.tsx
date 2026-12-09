"use client";
import { useState } from "react";
import { PageHeader } from "@/components/ui";
import ActivityFeed from "@/components/ActivityFeed";
import StudentDetail from "@/components/StudentDetail";

export default function ActivityLog() {
  const [student, setStudent] = useState<string | null>(null);
  return (
    <>
      <PageHeader title="Student activity" sub="Everything students do in the app: sign-ups, logins, lessons, cart, payments, community and workshops" />
      <ActivityFeed onStudent={setStudent} />
      {student && <StudentDetail userId={student} onClose={() => setStudent(null)} />}
    </>
  );
}
