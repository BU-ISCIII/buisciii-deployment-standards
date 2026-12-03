#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
template="$repo_root/scaffold/templates/common/container_install.sh.tmpl"
target="$(mktemp -d)"
trap 'rm -rf "$target"' EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }
require_text() {
    local pattern="$1" file="$2" description="$3"
    grep -Fq -- "$pattern" "$file" || fail "$description"
}

require_text 'GENERATED SERVICE/ADD-ON IMPLEMENTATION' "$template" \
    "common installer must mark its generated implementation"
custom_end_line="$(grep -n '# END BU-ISCIII APPLICATION: deployment-hooks' "$template" | cut -d: -f1)"
usage_line="$(grep -n '^usage()' "$template" | cut -d: -f1)"
generated_line="$(grep -n 'GENERATED SERVICE/ADD-ON IMPLEMENTATION' "$template" | cut -d: -f1)"
((custom_end_line < usage_line && usage_line < generated_line)) \
    || fail "only application hooks may appear in the customization section before usage"
require_text 'install_services={{INSTALL_SERVICES_LITERAL}}' "$template" \
    "common installer must receive normalized application services"
require_text 'permission_services={{PERMISSION_SERVICES_LITERAL}}' "$template" \
    "common installer must receive application/add-on permission services"
require_text 'configured_services={{CONFIGURED_SERVICES_LITERAL}}' "$template" \
    "common installer must receive configuration-owning components"
require_text 'prefix="${1^^}"' "$template" \
    "service environment prefixes must be derived generically"
require_text 'printf '\''%s\n'\'' "${prefix//-/_}"' "$template" \
    "hyphenated service names must map to valid environment prefixes"
require_text 'service_environment_value "$1" REPO_PATH' "$template" \
    "repository paths must use the generic settings lookup"
require_text 'service_environment_value "$1" INSTALL_PATH' "$template" \
    "installation paths must use the generic settings lookup"
require_text 'service_environment_value "$1" APP_UID' "$template" \
    "runtime UIDs must use the generic settings lookup"
require_text 'service_environment_value "$1" APP_GID' "$template" \
    "runtime GIDs must use the generic settings lookup"
require_text 'write_compose_environment_file' "$template" \
    "common installer must generate the prefixed Compose environment"
require_text 'resolve_service_container "$1"' "$template" \
    "container lookup must use the Podman-compatible shared resolver"
if grep -Fq 'ps -q "$1"' "$template"; then
    fail "container lookup must not pass a service to podman-compose ps"
fi
require_text 'prepare_host_bind_source_permissions()' "$template" \
    "common installer must expose host permission policy"
require_text 'prepare_running_container_mount_permissions()' "$template" \
    "common installer must expose running-mount permission policy"
require_text 'set_application_host_bind_permissions' "$template" \
    "generated host permissions must invoke the application extension hook"
require_text 'set_application_running_mount_permissions "$service_name" "$container_id"' "$template" \
    "generated running-mount permissions must invoke the application extension hook"
require_text 'load_test_deployment_data()' "$template" \
    "common installer must expose inline application test-data customization"
require_text 'application_supports_test_data=false' "$template" \
    "test-data capability must be explicit and disabled by default"
require_text '[ -f "$path" ] || die "Demo-data file not found for $service_name: $path"' "$template" \
    "demo-data paths must fail before deployment work starts"
require_text '[ "$mode" = test ] || [ "${#demo_data_by_service[@]}" -gt 0 ]' "$template" \
    "production demo data must require an explicit path"
require_text 'elif [ "$action" = install ] && [ "${#demo_data_by_service[@]}" -gt 0 ]' "$template" \
    "production demo data must use a separate opt-in branch"
require_text '--demo_data_map <service,path>' "$template" \
    "installer must document repeatable service-specific demo data"
require_text 'demo_data_by_service["$service_name"]=' "$template" \
    "validated demo data must be keyed by service"
require_text 'Duplicate --demo_data_map service' "$template" \
    "duplicate service mappings must be rejected"
require_text 'load_test_deployment_data "$demo_data_service" "$demo_data"' "$template" \
    "data loaders must receive the selected service and normalized path"
require_text '--skip_test_data_service <service>' "$template" \
    "installer must support selective fixture skipping"
require_text 'skip_test_data=true' "$template" \
    "production demo imports must not enable test fixtures"
require_text 'production --demo_data_map request' "$template" \
    "production data loading must remain explicit and documented"
require_text 'build_production_service "$service_name" "$context" "$dockerfile"' "$template" \
    "common installer must dispatch profile-owned production builds"
if grep -Eq 'VITE_API_BASE_URL|NEXT_PUBLIC_|id=install_conf' "$template"; then
    fail "common installer must not contain framework-specific build arguments"
fi
require_text 'deployment_compose -f "$compose_file" up -d --force-recreate' "$template" \
    "a successful build must recreate the complete topology in one invocation"
if grep -Fq '[ "$mode" = production ] || return 0' "$template"; then
    fail "host permission repair must run through the same workflow in test and production"
fi
require_text 'check_deployment_configuration "$mode" "$compose_env_file" "$compose_file"' "$template" \
    "common installer must cross-check deployment wiring"
require_text 'deployment_compose -f "$compose_file" config --quiet' "$template" \
    "Compose validation must be quiet by default"
check_line="$(grep -n 'check_deployment_configuration "$mode"' "$template" | cut -d: -f1)"
config_line="$(grep -n 'deployment_compose -f "$compose_file" config' "$template" | cut -d: -f1)"
build_line="$(grep -n '^# 6\.' "$template" | cut -d: -f1)"
((config_line < check_line && check_line < build_line)) \
    || fail "configuration check must run after Compose validation and before builds"
require_text 'echo "Running services and published ports:"' "$template" \
    "common installer must label the final service summary"
require_text 'deployment_compose -f "$compose_file" ps' "$template" \
    "common installer must print running services and resolved published ports"

if grep -Eq '\{\{(ENV_PREFIX|REPO_PATH|INSTALL_PATH|UID|GID)_CASES\}\}' "$template"; then
    fail "generic settings lookups must not use generated service case tables"
fi

python3 "$repo_root/scripts/scaffold.py" init "$target" \
    --config "$repo_root/tests/fixtures/mixed_project.json" >/dev/null
generated="$target/container_install.sh"
bash -n "$generated"
require_text 'print_service_summary' "$generated" \
    "generated installer must print the final Compose service summary"
require_text 'install_services=(web api)' "$generated" \
    "mixed installer must place the repository-owned service first"
require_text 'permission_services=(web api example-orchestrator-apache example-orchestrator-keycloak-db example-orchestrator-keycloak)' "$generated" \
    "mixed installer must include add-ons in permission repair"
require_text 'configured_services=(web api apache keycloak)' "$generated" \
    "application and add-on configurations must share one mapping interface"
require_text 'api) echo django' "$generated" \
    "mixed installer must dispatch the Django profile"
require_text 'web) echo react-vite' "$generated" \
    "mixed installer must dispatch the React profile"
require_text 'stage_container_runtime_config' "$generated" \
    "generated Django callback must stage protected runtime configuration"
require_text 'service_environment_value "$1" REPO_PATH' "$generated" \
    "repository paths must come from rendered service settings"
require_text 'service_environment_value "$1" INSTALL_PATH' "$generated" \
    "installation paths must come from rendered service settings"
require_text '--build-arg APP_PORT="$(service_environment_value' "$generated" \
    "Django builds must receive the settings-owned application port"
require_text '--build-arg APP_REPO_PATH="$(service_repo_path' "$generated" \
    "Django builds must receive the settings-owned repository path"
require_text 'load_compose_environment_file "$compose_env_file"' "$generated" \
    "installer must load the generated values before host preparation and direct builds"
require_text '--build-arg VITE_API_BASE_URL="$(service_environment_value "$service_name" VITE_API_BASE_URL)"' "$generated" \
    "React builds must consume the value rendered into the shared environment"
require_text '--secret "id=install_conf,src=' "$generated" \
    "Django builds must use an ephemeral settings secret"
require_text 'apache_running_mount_permission_spec=()' "$generated" \
    "Apache must declare an explicit running-mount spec"
require_text 'keycloak_running_mount_permission_spec=(' "$generated" \
    "Keycloak must declare a separate running-mount spec"
require_text 'keycloak_db_running_mount_permission_spec=(' "$generated" \
    "Keycloak database must declare its own volume permission spec"
require_text 'KEYCLOAK_REALM_TEMPLATE_PATH' "$generated" \
    "Keycloak must render a repository-owned realm template"
require_text 'render_json_environment_template' "$generated" \
    "Keycloak realm staging must use JSON-safe environment rendering"
require_text '"$realm_file|1000:0|0640"' "$generated" \
    "staged realm JSON must be readable only by Keycloak's runtime identity"
require_text 'keycloak-db' \
    "$repo_root/scaffold/templates/addons/keycloak/container_install/permission-services.txt.tmpl" \
    "Keycloak must own its permission-service declaration"
require_text 'apache' \
    "$repo_root/scaffold/templates/addons/apache/container_install/permission-services.txt.tmpl" \
    "Apache must own its permission-service declaration"

installer_compiler_source="$(sed -n \
    '/^def service_container_installer_compilation(/,/^def profile_container_installer_compilation(/p' \
    "$repo_root/scripts/scaffold.py")"
if grep -Fq 'DJANGO_TEMPLATE_PATH_SHELL' <<<"$installer_compiler_source"; then
    fail "generic installer compilation must not calculate Django-only paths"
fi
if grep -Fq 'production-build.case' <<<"$installer_compiler_source"; then
    fail "generic installer compilation must not own profile build callbacks"
fi
if grep -Fq 'if addon ==' <<<"$installer_compiler_source"; then
    fail "generic installer compilation must discover add-on callbacks"
fi

previous=0
for section in {1..11}; do
    line="$(grep -n "# $section\." "$generated" | head -n 1 | cut -d: -f1)"
    [ -n "$line" ] && ((line > previous)) || fail "lifecycle section $section is missing or out of order"
    previous="$line"
done

echo "Common container installer template tests passed."
