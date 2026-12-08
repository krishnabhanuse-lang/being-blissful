"use client";
import { supabase } from "./supabase";
import { must } from "./useLoad";

export type CourseLite = { id: string; title: string; slug: string; is_published: boolean };

export const listCourses = () =>
  must<CourseLite[]>(supabase().from("courses").select("id,title,slug,is_published").order("sort_order").order("title"));
