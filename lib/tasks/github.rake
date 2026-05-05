namespace :github do
  desc "Ingest GitHub Push events. Runs continuously unless INGEST_CYCLES is set."
  task ingest: :environment do
    max_cycles = ENV["INGEST_CYCLES"]&.to_i

    orchestrator = IngestionOrchestrator.new(max_cycles: max_cycles)
    orchestrator.run
  end

  desc "Enrich push events with pending or failed enrichment (manual / batch retry)"
  task enrich: :environment do
    EnrichmentService.new.enrich_pending(batch_size: 100)
  end
end
