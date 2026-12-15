# frozen_string_literal: true

require "net/http"
require "ipaddr"
require "resolv"

# GET for user-supplied URLs. Connects only to public addresses, pins the connection to the address it
# checked (so a second DNS answer can't swap in a private one), and re-checks every redirect hop.
class SafeHttp
  class Error < StandardError; end
  class Blocked < Error; end
  class Unresolvable < Error; end
  class Timeout < Error; end

  Response = Data.define(:status, :url, :content_type, :body, :headers) do
    def ok? = status.between?(200, 299)
  end

  PORTS = [ 80, 443 ].freeze
  CONNECT_ERRORS = [ Net::OpenTimeout, Errno::ENETUNREACH, Errno::EHOSTUNREACH, Errno::ECONNREFUSED,
                     Errno::EADDRNOTAVAIL ].freeze
  MAX_REDIRECTS = 3
  OPEN_TIMEOUT = 5
  READ_TIMEOUT = 5
  # READ_TIMEOUT is per read, so a server sending a byte every few seconds would otherwise hold a job worker for days.
  TOTAL_TIMEOUT = 20
  USER_AGENT = "VoyageProjectChecks/1.0 (+https://hackclub.com)"

  BLOCKED_RANGES = %w[
    0.0.0.0/8 10.0.0.0/8 100.64.0.0/10 127.0.0.0/8 169.254.0.0/16 172.16.0.0/12 192.0.0.0/24
    192.0.2.0/24 192.168.0.0/16 198.18.0.0/15 198.51.100.0/24 203.0.113.0/24 224.0.0.0/4 240.0.0.0/4
    ::/128 ::1/128 64:ff9b::/96 64:ff9b:1::/48 100::/64 2001:db8::/32 2002::/16 fc00::/7 fe80::/10 ff00::/8
  ].map { |range| IPAddr.new(range) }.freeze

  class_attribute :resolver, default: ->(host) { Resolv.getaddresses(host) }

  def self.get(url, max_bytes: 1.megabyte) = new(max_bytes: max_bytes).get(url)

  def self.blocked_address?(address)
    ip = IPAddr.new(address)
    ip = ip.native if ip.ipv4_mapped? || ip.ipv4_compat?
    BLOCKED_RANGES.any? { |range| range.family == ip.family && range.include?(ip) }
  rescue IPAddr::InvalidAddressError
    true
  end

  def initialize(max_bytes:)
    @max_bytes = max_bytes
  end

  def get(url)
    uri = parse(url)
    ::Timeout.timeout(TOTAL_TIMEOUT, SafeHttp::Timeout, "#{uri.host} took longer than #{TOTAL_TIMEOUT}s") do
      (MAX_REDIRECTS + 1).times do
        response = request(uri)
        location = response.headers["location"]
        return response unless response.status.between?(300, 399) && location.present?

        uri = parse(URI.join(uri.to_s, location).to_s)
      end
      raise Error, "more than #{MAX_REDIRECTS} redirects"
    end
  rescue URI::Error => e
    raise Error, "bad redirect: #{e.message}"
  end

  private

  def parse(url)
    uri = URI.parse(url.to_s.strip)
    raise Error, "not an http(s) URL" unless uri.is_a?(URI::HTTP) && uri.host.present?
    raise Blocked, "port #{uri.port} is not allowed" unless PORTS.include?(uri.port)
    raise Error, "URLs with credentials are not allowed" if uri.userinfo.present?

    uri
  rescue URI::InvalidURIError => e
    raise Error, "unparseable URL: #{e.message}"
  end

  def resolve(host)
    addresses = Array(resolver.call(host.delete_prefix("[").delete_suffix("]")))
    raise Unresolvable, "#{host} does not resolve" if addresses.empty?
    raise Blocked, "#{host} points to a private network address" if addresses.any? { |a| self.class.blocked_address?(a) }

    addresses.partition { |a| IPAddr.new(a).ipv4? }.flatten
  end

  # Hosts often publish an IPv6 address first while the server running the check has no IPv6 route.
  def request(uri)
    addresses = resolve(uri.host)
    addresses.each_with_index do |address, index|
      return request_from(uri, address)
    rescue *CONNECT_ERRORS
      raise if index == addresses.size - 1
    end
  rescue Net::OpenTimeout, Net::ReadTimeout => e
    raise Timeout, "#{uri.host} timed out (#{e.class.name.demodulize})"
  rescue SocketError, OpenSSL::SSL::SSLError, SystemCallError, IOError, EOFError,
         Net::HTTPBadResponse, Net::ProtocolError, Zlib::Error => e
    raise Error, "#{uri.host}: #{e.message}"
  end

  def request_from(uri, address)
    http = Net::HTTP.new(uri.host, uri.port)
    http.ipaddr = address
    http.use_ssl = uri.scheme == "https"
    http.open_timeout = OPEN_TIMEOUT
    http.read_timeout = READ_TIMEOUT

    get = Net::HTTP::Get.new(uri)
    get["User-Agent"] = USER_AGENT
    get["Accept"] = "text/html,application/xhtml+xml,*/*;q=0.8"

    http.start do
      http.request(get) do |response|
        return Response.new(status: response.code.to_i, url: uri.to_s,
                            content_type: response.content_type.to_s,
                            body: read_capped(response),
                            headers: response.each_header.to_h)
      end
    end
  end

  # Stops reading once the cap is hit; reachability only needs the first bytes.
  def read_capped(response)
    body = +""
    catch(:full) do
      response.read_body do |chunk|
        body << chunk
        throw :full if body.bytesize >= @max_bytes
      end
    end
    body.byteslice(0, @max_bytes)
  end
end
