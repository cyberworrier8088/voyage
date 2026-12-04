require "vips"

# libvips defaults to one worker thread per host core and a 100MB operation cache, shared by every Puma thread.
# Puma already runs requests in parallel, so one vips thread per call keeps image work inside the pod's memory limit.
Vips.concurrency_set(1)
Vips.cache_set_max_mem(16 * 1024 * 1024)
