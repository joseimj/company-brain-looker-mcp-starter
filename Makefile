SHELL := /bin/bash
.PHONY: validate tf-init tf-plan tf-apply bq-init bq-init-preview bq-seed bq-verify-acls smoke-test

PROJECT_ID ?=
DATASET_ID ?= company_brain
BQ_LOCATION ?= US
BQ_CONNECTION_ID ?= us.vertex_ai_conn
EMBEDDING_MODEL ?= text-embedding-005

validate:
	python3 scripts/validate_repo.py

tf-init:
	terraform -chdir=infra init

tf-plan:
	terraform -chdir=infra plan

tf-apply:
	terraform -chdir=infra apply

bq-init:
	@test -n "$(PROJECT_ID)" || (echo "Set PROJECT_ID=<gcp-project-id>" && exit 1)
	sed -e "s|__PROJECT_ID__|$(PROJECT_ID)|g" \
	    -e "s|__DATASET_ID__|$(DATASET_ID)|g" \
	    -e "s|__BQ_CONNECTION_ID__|$(BQ_CONNECTION_ID)|g" \
	    -e "s|__EMBEDDING_MODEL__|$(EMBEDDING_MODEL)|g" \
	    bigquery/01_schema_and_indexes.sql | bq query --use_legacy_sql=false --location=$(BQ_LOCATION) --project_id=$(PROJECT_ID)

bq-init-preview:
	@test -n "$(PROJECT_ID)" || (echo "Set PROJECT_ID=<gcp-project-id>" && exit 1)
	sed -e "s|__PROJECT_ID__|$(PROJECT_ID)|g" \
	    -e "s|__DATASET_ID__|$(DATASET_ID)|g" \
	    -e "s|__BQ_CONNECTION_ID__|$(BQ_CONNECTION_ID)|g" \
	    -e "s|__EMBEDDING_MODEL__|$(EMBEDDING_MODEL)|g" \
	    bigquery/02_autonomous_ai_search_preview.sql | bq query --use_legacy_sql=false --location=$(BQ_LOCATION) --project_id=$(PROJECT_ID)

bq-seed:
	@test -n "$(PROJECT_ID)" || (echo "Set PROJECT_ID=<gcp-project-id>" && exit 1)
	sed -e "s|__PROJECT_ID__|$(PROJECT_ID)|g" \
	    -e "s|__DATASET_ID__|$(DATASET_ID)|g" \
	    bigquery/03_sample_seed_data.sql | bq query --use_legacy_sql=false --location=$(BQ_LOCATION) --project_id=$(PROJECT_ID)

bq-verify-acls:
	@test -n "$(PROJECT_ID)" || (echo "Set PROJECT_ID=<gcp-project-id>" && exit 1)
	sed -e "s|__PROJECT_ID__|$(PROJECT_ID)|g" \
	    -e "s|__DATASET_ID__|$(DATASET_ID)|g" \
	    bigquery/04_verify_acls.sql | bq query --use_legacy_sql=false --location=$(BQ_LOCATION) --project_id=$(PROJECT_ID)

smoke-test:
	./scripts/smoke_test.sh
