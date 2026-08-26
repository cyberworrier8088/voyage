# frozen_string_literal: true

# Which proxy IPs may rewrite the client address, read from TRUSTED_PROXIES
# as a comma-separated list of IPs or CIDRs.
#
# This decides whether `request.remote_ip` believes an X-Forwarded-For chain,
# and the rate limiter keys its buckets on that address. Get it wrong in
# either direction and throttling breaks:
#
#   * deploy behind a load balancer whose IP is NOT trusted and every request
#     shares one bucket — legitimate visitors get 429'd together;
#   * leave the default (all RFC1918 ranges trusted) with the app reachable
#     from inside the network, and anybody can rotate fake X-Forwarded-For
#     values into fresh buckets.
#
# Set it once per deployment to exactly the proxies that sit in front of the
# app. Unset, the app keeps Rack's permissive defaults (development behaves).
require "ipaddr"

proxies = Array(ENV["TRUSTED_PROXIES"]).flat_map { |list| list.split(",") }
                                        .map(&:strip)
                                        .reject(&:blank?)
                                        .filter_map { |entry|
                                          begin
                                            IPAddr.new(entry)
                                          rescue IPAddr::InvalidAddressError
                                            Rails.logger.warn(
                                              "[boot] TRUSTED_PROXIES entry #{entry.inspect} is not an IP or CIDR, ignored"
                                            )
                                            nil
                                          end
                                        }

if proxies.any?
  Rails.application.config.action_dispatch.trusted_proxies = proxies
end
