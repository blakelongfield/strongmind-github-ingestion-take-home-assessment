FactoryBot.define do
  factory :push_event do
    sequence(:github_id) { |n| "event_#{n}" }
    repo_id      { "12345" }
    repo_name    { "octocat/hello-world" }
    sequence(:push_id) { |n| "push_#{n}" }
    ref          { "refs/heads/main" }
    head         { "abc123def456" }
    # `before` is reserved in FactoryBot (callbacks); use add_attribute for the column.
    add_attribute(:before) { "000000000000" }
    actor_login  { "octocat" }
    enrichment_status { "pending" }
    raw_payload  do
      {
        "id"   => github_id,
        "type" => "PushEvent",
        "actor" => { "login" => actor_login, "url" => "https://api.github.com/users/#{actor_login}" },
        "repo"  => { "id" => repo_id, "name" => repo_name, "url" => "https://api.github.com/repos/#{repo_name}" },
        "payload" => {
          "push_id" => push_id,
          "ref"     => ref,
          "head"    => head,
          "before"  => "000000000000",
        },
      }
    end
  end

  factory :actor_enrichment do
    login          { "octocat" }
    github_user_id { 1 }
    name           { "The Octocat" }
    avatar_url     { "https://github.com/images/octocat.png" }
    raw_payload    { { "login" => login, "id" => github_user_id } }
  end

  factory :repo_enrichment do
    github_repo_id { "12345" }
    full_name      { "octocat/hello-world" }
    language       { "Ruby" }
    stargazers_count { 42 }
    forks_count    { 7 }
    private        { false }
    default_branch { "main" }
    owner_login    { "octocat" }
    raw_payload    { { "id" => github_repo_id, "full_name" => full_name } }
  end
end
