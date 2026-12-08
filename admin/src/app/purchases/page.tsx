import AdminGate from "@/components/AdminGate";
import PurchaseQueue from "./PurchaseQueue";

export const metadata = { title: "Payments · BEING BLISSFUL™ Admin" };

export default function PurchasesPage() {
  return (
    <AdminGate>
      <PurchaseQueue />
    </AdminGate>
  );
}
