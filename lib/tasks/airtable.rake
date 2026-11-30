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
