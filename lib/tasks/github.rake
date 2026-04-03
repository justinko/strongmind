namespace :github do
  desc "Ingest GitHub PushEvents from the public events API"
  task ingest: :environment do
    EventIngester.new.ingest
  end
end
