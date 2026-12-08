# Payments and enrollment

## Today: manual verification
1. The student opens a locked course → **Unlock course**.
2. They see the price and the course's **payment instructions** (UPI ID / bank details, set per course in `courses.payment_instructions`).
3. They pay outside the app, then submit the **UTR / transaction reference** and a **screenshot**.
   - The screenshot goes to the private `payment-proofs/{student_id}/…` bucket (only that student and admins can read it).
   - The amount is copied from the course **on the server**. Students can't change it.
   - Only one pending request per student per course, and a reference can't be reused.
4. The admin opens **Admin → Payments**, checks the reference against the bank or UPI statement, views the screenshot, and taps **Approve** or **Reject (with a reason)**.
5. **Approve** runs `approve_purchase_request()` → `grant_enrollment()`: it creates or renews the enrollment (with `access_days` if set) and sends a "You're enrolled!" notification. The course unlocks right away in the app.
6. **Reject** sends the reason to the student, who can correct it and submit again.

## Later: Razorpay (no app redesign needed)
Everything already funnels through one server function, `grant_enrollment(user, course, source, …)`, and `purchase_requests` already has `provider` (`manual` | `razorpay`) and `provider_ref`.

To add Razorpay:
1. **Edge Function `razorpay-create-order`**: creates a Razorpay order for the course price (read from the DB) and stores a `purchase_requests` row with `provider = 'razorpay'`, status `pending`.
2. **App**: adds a "Pay online" option (`PaymentMethod.razorpay` already exists) that opens Razorpay Checkout with that order.
3. **Edge Function `razorpay-webhook`**: verifies the `X-Razorpay-Signature` with the webhook secret, then marks the request approved and calls `grant_enrollment(..., 'purchase', null, request_id)`. Idempotent thanks to the unique `(provider, provider_ref)` index.
4. Keep manual verification as a fallback for students who pay by bank transfer.

Secrets (`RAZORPAY_KEY_SECRET`, `RAZORPAY_WEBHOOK_SECRET`) live only in Supabase Edge Function secrets.
