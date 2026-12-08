"use client";
import { useCallback, useEffect, useRef, useState } from "react";
import { errorMessage } from "./supabase";

/** Runs an async loader whenever deps change (or reload() is called).
 *  deps must be JSON-serialisable values (ids, filters). State is only set from the
 *  promise callback, as the React hooks lint rules require. */
export function useLoad<T>(loader: () => Promise<T>, deps: unknown[]) {
  const [state, setState] = useState<{ data: T | null; error: string | null; loading: boolean }>({
    data: null, error: null, loading: true,
  });
  const [key, setKey] = useState(0);
  const loaderRef = useRef(loader);
  useEffect(() => {
    loaderRef.current = loader;
  });
  const depKey = JSON.stringify(deps);

  useEffect(() => {
    let active = true;
    loaderRef.current().then(
      (data) => active && setState({ data, error: null, loading: false }),
      (e) => active && setState((s) => ({ ...s, error: errorMessage(e), loading: false })),
    );
    return () => {
      active = false;
    };
  }, [depKey, key]);

  const reload = useCallback(() => setKey((k) => k + 1), []);
  return { ...state, reload };
}

/** Throws Supabase errors so useLoad / try-catch can handle them uniformly. */
export async function must<T = unknown>(p: PromiseLike<{ data: unknown; error: unknown }>): Promise<T> {
  const { data, error } = await p;
  if (error) throw error;
  return data as T;
}
