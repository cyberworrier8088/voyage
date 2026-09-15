import { createConsumer } from "@rails/actioncable"

let shared = null

// One socket per tab: controllers come and go with Turbo, the connection should not.
export function consumer() {
  shared ||= createConsumer()
  return shared
}
