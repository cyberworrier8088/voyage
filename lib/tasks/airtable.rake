# frozen_string_literal: true

# Nothing here renames, retypes or deletes anything: the base is shared with people outside this app,
# and a migration that quietly reshapes somebody else's column is not one worth having.
namespace :airtable do
  desc "Create or extend the Voyage tables in Airtable"
  task setup: :environment do
    unless Rails.application.config.airtable.pat.present?
      abort "No Airtable token. Set AIRTABLE_PAT or credentials `airtable.pat`."
    end

    client = Airtable::Client.new

    if Rails.application.config.airtable.base_id.blank?
      puts "AIRTABLE_BASE_ID is not set. Bases this token can see:"
      client.bases.each { |base| puts "  #{base['id']}  #{base['name']}" }
      puts "\nPut one of those ids in .env as AIRTABLE_BASE_ID and run this again."
      next
    end

    live = client.tables.index_by { |table| table["name"] }

    Airtable::Schema.tables.each do |name, fields|
      table = live[name]

      if table.nil?
        client.create_table(name: name, fields: fields)
        puts "created #{name} with #{fields.length} fields"
        next
      end

      have = table["fields"].map { |field| field["name"] }.to_set
      missing = fields.reject { |field| have.include?(field[:name]) }

      missing.each do |field|
        client.create_field(table_id: table["id"], field: field)
        puts "added #{name}.#{field[:name]}"
      end

      extra = have - fields.map { |field| field[:name] }
      puts "left alone in #{name}: #{extra.to_a.join(', ')}" if extra.any?
      puts "#{name}: #{missing.empty? ? 'already up to date' : "added #{missing.length}"}"
    end
  end

  desc "Check that every email template tag is a Loops property the Users table syncs"
  task loops_properties: :environment do
    prefix = Airtable::Schema.loops_column("")
    properties = Airtable::Schema.user_fields.filter_map { |field| field[:name].delete_prefix(prefix) if field[:name].start_with?(prefix) }
    puts properties

    templates = Rails.root.glob("emails/*/index.mjml")
    unknown = templates.to_h do |path|
      tags = path.read.scan(/\{(\w+)\}/).flatten.uniq - %w[unsubscribe_link]
      [ path.parent.basename.to_s, tags - properties ]
    end.reject { |_, tags| tags.empty? }

    unknown.each { |name, tags| puts "#{name} uses tags with no column: #{tags.join(', ')}" }
    puts "checked #{templates.length} email templates" if unknown.empty?
  end

  desc "Add the reviewer's hour justification to YSWS rows exported without it (WRITE=1 to write)"
  task backfill_hour_justifications: :environment do
    abort "The YSWS base isn't configured." unless Airtable::YswsExport.configured?

    write = ENV["WRITE"] == "1"
    tally = Hash.new(0)

    HourReview.exported.live.includes(:project).find_each do |review|
      outcome =
        if review.project.nil?
          :project_deleted
        else
          begin
            Airtable::YswsRecord.add_hour_justification!(review, dry_run: !write)
          rescue Airtable::Client::RateLimited => e
            sleep e.retry_after
            retry
          rescue Airtable::Client::Error => e
            "error: #{e.message}"
          end
        end

      tally[outcome.is_a?(Symbol) ? outcome : :error] += 1
      puts "#{review.airtable_record_id} round #{review.id}: #{outcome}"
      sleep AirtableSyncJob::PAUSE_BETWEEN_BATCHES
    end

    puts "#{write ? 'written' : 'dry run, nothing written'}: #{tally.to_a.map { |k, v| "#{k} #{v}" }.join(', ')}"
  end

  desc "Push every shop order to the Transactions table again"
  task resync_orders: :environment do
    abort "Airtable is not configured." unless Airtable::Client.configured?

    ShopOrder.find_each do |order|
      ShopTransactionJob.perform_now(order.id)
      sleep AirtableSyncJob::PAUSE_BETWEEN_BATCHES
    end
    puts "pushed #{ShopOrder.count} orders"
  end
end
