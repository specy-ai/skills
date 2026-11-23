# Proposed model changes — orders.domain

Written by `specy:domain-stubs` for the model's owner. **None is applied**: each was tried on a copy of the
model, validated, and the executability report run on the copy.

Report before: 16 executable, 6 with a stub, 0 not executable (`specy report orders.domain --json`).

## 1. Declare the `Shipping` module the orders module depends on

**Closes:** OPS-S02 on `Order."Notify customer when order is confirmed"`: "Shipping.PrepareShipment names
Shipping, which the loaded model does not declare". The operation calls
`Shipping.PrepareShipment(orderId = Order.id)`, and the orders module states `depends on { Shipping }`,
but no file of the model declares it, so the interpreter can only record the call.

**Change:** a `Shipping` module with the command the call names, the aggregate whose operation handles it,
and the event that operation raises. The names are the ones the call already uses; `Shipment`, its fields
and `ShipmentPrepared` are assumptions for the owner to correct.

```diff
--- a/orders.domain
+++ b/orders.domain
@@ -792,3 +792,44 @@
         effects NotifyPaymentRefund
     }
 }
+
+module Shipping :: "Shipments of confirmed orders" {
+
+    aggregate Shipment :: "The parcel of one order" {
+        identity id : uuid
+        fields {
+            orderId : uuid
+            preparedAt : datetime
+        }
+
+        operations {
+            "Prepare a shipment" on PrepareShipment {
+                unsafe
+                creates Shipment {
+                    orderId = prepareShipment.orderId
+                    preparedAt = now()
+                }
+                emits ShipmentPrepared {
+                    shipmentId = Shipment.id
+                    orderId = Shipment.orderId
+                }
+            }
+        }
+    }
+
+    command PrepareShipment {
+        identity commandId : uuid
+        fields {
+            orderId : uuid
+        }
+    }
+
+    event ShipmentPrepared {
+        about Shipment
+        caused-by PrepareShipment
+        fields {
+            shipmentId : uuid
+            orderId : uuid
+        }
+    }
+}
```

**Report on the copy:** 17 executable (the new "Prepare a shipment"), 6 with a stub;
"Notify customer when order is confirmed" keeps OPS-S01 and OPS-W01 and loses OPS-S02: the call now runs
"Prepare a shipment", and a shipment exists after each confirmation notice.

**What it changes in behaviour:** confirming an order now creates a `Shipment` (through the notification
the confirmation sets off) and raises `ShipmentPrepared`. If the shipping context is meant to live in
another model, load that model beside this one instead: the call then resolves the same way.
