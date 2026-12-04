# frozen_string_literal: true

# Each source is a full 1500x1500 canvas with the part in place. Pure lime (#00ff00) marks the area the member
# can colour; anything else is kept as drawn in a `<layer>_fixed` file. A source with no lime is tintable all over.
namespace :avatar do
  desc "Import part PNGs from a directory into a layer, numbered after the existing ones: avatar:import[headwear,/path/to/dir]"
  task :import, [ :layer, :dir ] => :environment do |_, args|
    require "vips"

    layer = args.fetch(:layer)
    abort "unknown layer #{layer}" unless Avatar::CHOSEN.include?(layer)
    files = Dir.glob(File.join(args.fetch(:dir), "*.png")).sort_by { |file| File.basename(file) }
    abort "no png files in #{args[:dir]}" if files.empty?

    root = Avatar::ROOT
    FileUtils.mkdir_p([ root.join(layer), root.join("#{layer}_fixed"), root.join("thumbs") ])
    next_number = Avatar.options(layer).map(&:to_i).max.to_i + 1
    thumb_size = 112

    thumb = lambda do |image, box, path|
      crop = image.crop(*box)
      crop.resize(thumb_size.fdiv([ crop.width, crop.height ].max))
          .gravity(:centre, thumb_size, thumb_size, extend: :background, background: [ 0, 0, 0, 0 ])
          .write_to_file(path.to_s)
    end

    files.each_with_index do |file, index|
      name = (next_number + index).to_s
      image = Vips::Image.new_from_file(file)
      abort "#{file} is #{image.width}x#{image.height}, expected #{Avatar::CANVAS} square" unless image.width == Avatar::CANVAS && image.height == Avatar::CANVAS
      abort "#{file} has no alpha channel" unless image.bands == 4

      r, g, b, a = (0..3).map { |band| image[band] }
      lime = ((g - r.maxpair(b) - 100) * 2.55).cast(:uchar)
      has_lime = lime.max > 0
      tint_alpha = has_lime ? (a * (lime / 255.0)).cast(:uchar) : a
      fixed_alpha = (a - tint_alpha).cast(:uchar)

      tint = tint_alpha.new_from_image([ 0, 255, 0 ]).bandjoin(tint_alpha).copy(interpretation: :srgb)
      tint.write_to_file(root.join(layer, "#{name}.png").to_s)

      left, top, width, height = a.find_trim(threshold: 1, background: [ 0 ])
      box = [ left, top, width, height ]
      thumb.call(tint, box, root.join("thumbs", "#{layer}-#{name}.png"))

      fixed = has_lime && fixed_alpha.max > 0
      if fixed
        image[0..2].bandjoin(fixed_alpha).copy(interpretation: :srgb).write_to_file(root.join("#{layer}_fixed", "#{name}.png").to_s)
        thumb.call(image[0..2].bandjoin(fixed_alpha), box, root.join("thumbs", "#{layer}-#{name}-fixed.png"))
      end
      puts "#{layer}/#{name} <- #{File.basename(file)}#{" (+fixed)" if fixed}"
    end

    Rake::Task["avatar:web"].invoke
  end

  desc "Write the WebP copies the avatar maker shows in the browser, skipping ones newer than their source"
  task web: :environment do
    require "vips"

    Dir.glob(Avatar::ROOT.join("*", "*.png")).each do |source|
      folder = File.basename(File.dirname(source))
      next if folder == "thumbs"

      target = Avatar::ROOT.join("web", folder, "#{File.basename(source, ".png")}.webp")
      next if target.exist? && target.mtime >= File.mtime(source)

      FileUtils.mkdir_p(target.dirname)
      Vips::Image.thumbnail(source, Avatar::WEB_SIZE, height: Avatar::WEB_SIZE, size: :force)
                 .write_to_file(target.to_s, lossless: true, effort: 4, strip: true)
      puts target.relative_path_from(Avatar::ROOT)
    end
  end
end
