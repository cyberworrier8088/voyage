# frozen_string_literal: true

# Proxy IPs allowed to rewrite request.remote_ip via X-Forwarded-For, from
# TRUSTED_PROXIES (comma-separated IPs/CIDRs). The rate limiter keys buckets
# on remote_ip, so this must match exactly what's in front of the app:
# too narrow and legit traffic behind an untrusted LB shares one bucket;
# too broad (e.g. default RFC1918 trust) and X-Forwarded-For can be spoofed
# to dodge rate limits. Unset keeps Rack's permissive defaults.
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
