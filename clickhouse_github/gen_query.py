#!/usr/bin/env python3
"""Generates clickhouse_github/fragments.graphql from GitHub's public GraphQL schema.

    python3 clickhouse_github/gen_query.py [schema.graphql] > clickhouse_github/fragments.graphql

The schema is https://docs.github.com/public/fpt/schema.docs.graphql (downloaded when no path is
given). The output is committed, so the crawler needs neither the schema nor graphql-core; rerun
this when GitHub adds event types, and review the diff.

Why generated: a pull request's timeline alone has about seventy item types (LabeledEvent,
RenamedTitleEvent, ReviewDismissedEvent, ...), each with its own fields, and GraphQL has no
wildcard. Written by hand the fragments would be incomplete on day one and fall further behind as
GitHub adds types. Generated, every scalar field of every type we read is selected.

The rules, per field of a type we read in full:
  - scalars and enums: selected, except viewer* (depends on who asks), *HTML / bodyText (derived
    from the Markdown `body` we keep), and deprecated fields;
  - a field pointing at another node (anything implementing Node): a reference - __typename, id,
    and the few fields that identify it (login, name, number, oid, ...). The node itself is read
    where it lives, not again under every pointer to it;
  - a field pointing at a value object (no id, e.g. GitActor, ReactionGroup): embedded;
  - connections: skipped, except the small ones listed in INLINE. The big ones (timeline,
    comments, reactions, edit history) are paginated by the crawler as separate requests,
    because the GraphQL cost of a nested connection is charged on its `first`, not on what it
    returns.
"""
import sys
import urllib.request

from graphql import build_schema, is_required_argument
from graphql.type import (GraphQLEnumType, GraphQLInterfaceType, GraphQLList, GraphQLNonNull,
                          GraphQLObjectType, GraphQLScalarType, GraphQLUnionType)

SCHEMA_URL = "https://docs.github.com/public/fpt/schema.docs.graphql"

# Types read in full. Timeline item types are added from the two unions below.
FULL_TYPES = [
    "Repository", "Issue", "PullRequest", "Discussion",
    "IssueComment", "PullRequestReview", "PullRequestReviewComment", "PullRequestReviewThread",
    "DiscussionComment", "CommitComment", "Release", "ReleaseAsset", "Label", "Milestone",
    "Reaction", "UserContentEdit", "User", "Bot", "Organization", "Mannequin", "Commit",
    "DiscussionCategory", "IssueType",
]
TIMELINE_UNIONS = ["PullRequestTimelineItems", "IssueTimelineItems"]

# Fields that error or are meaningless for an outside reader, found by running the crawler.
SKIP = {
    "Repository": {"codeowners", "contactLinks", "isUserConfigurationRepository", "visibility",
                   "planFeatures", "securityPolicyUrl", "isSecurityPolicyEnabled", "codeOfConduct",
                   "interactionAbility", "issueTemplates", "pullRequestTemplates",
                   "hasVulnerabilityAlertsEnabled", "squashPrTitleUsedAsDefault",
                   "mergeCommitMessage", "mergeCommitTitle", "squashMergeCommitMessage",
                   "squashMergeCommitTitle", "webCommitSignoffRequired", "autoMergeAllowed",
                   "deleteBranchOnMerge", "rebaseMergeAllowed", "squashMergeAllowed",
                   "mergeCommitAllowed", "allowUpdateBranch", "repositoryCustomPropertyValue",
                   "suggestedActors", "ruleset", "isBlankIssuesEnabled", "mergeQueue",
                   "issueTypes", "pinnedIssues", "pinnedDiscussions", "pinnedEnvironments",
                   "contributingGuidelines", "object", "openGraphImageUrl", "usesCustomOpenGraphImage",
                   "projectsResourcePath", "projectsUrl", "sshUrl", "mirrorUrl"},
    "Organization": {"ipAllowListEnabledSetting", "ipAllowListForInstalledAppsEnabledSetting",
                     "notificationDeliveryRestrictionEnabledSetting", "requiresTwoFactorAuthentication",
                     "webCommitSignoffRequired", "membersCanForkPrivateRepositories",
                     "organizationBillingEmail", "interactionAbility", "announcementBanner",
                     "archivedAt", "isVerified", "viewerIsFollowing", "monthlyEstimatedSponsorsIncomeInCents",
                     "estimatedNextSponsorsPayoutInCents", "ruleset", "sponsorsListing",
                     "sponsorsActivities", "lifetimeReceivedSponsorshipValues", "mannequin",
                     "projectV2", "lists", "teamsUrl", "teamsResourcePath", "newTeamUrl",
                     "newTeamResourcePath", "samlIdentityProvider"},
    "User": {"interactionAbility", "isEmployee", "isGitHubStar", "isSiteAdmin", "isCampusExpert",
             "isDeveloperProgramMember", "isBountyHunter", "isSponsoringViewer", "canReceiveOrganizationEmailsWhenNotificationsRestricted",
             "monthlyEstimatedSponsorsIncomeInCents", "estimatedNextSponsorsPayoutInCents",
             "sponsorsListing", "lifetimeReceivedSponsorshipValues", "projectV2", "hasSponsorsListing",
             "copilotEndpoints", "enterprises", "lists", "contributionsCollection", "anyPinnableItems",
             "isFollowingViewer", "isViewer", "itemShowcase", "pinnedItemsRemaining", "projectsResourcePath",
             "projectsUrl", "sponsorshipForViewerAsSponsor", "sponsorshipForViewerAsSponsorable",
             "suggestedListNames", "totalSponsorshipAmountAsSponsorInCents", "userViewType"},
    "Mannequin": {"email"},
    "PullRequest": {"autoMergeRequest", "mergeQueueEntry", "mergeStateStatus", "mergeable",
                    "canBeRebased", "isInMergeQueue", "isMergeQueueEnabled", "suggestedReviewerActors",
                    "potentialMergeCommit", "revertResourcePath", "revertUrl", "viewerMergeHeadlineText",
                    "viewerMergeBodyText", "reviewDecision", "statusCheckRollup", "baseRepository",
                    "headRepositoryOwner"},
    "Commit": {"tree", "file", "history", "blame", "checkSuites", "deployments", "associatedPullRequests",
               "onBehalfOf", "signature", "status", "statusCheckRollup", "additions", "deletions",
               "changedFilesIfAvailable", "commitResourcePath", "commitUrl", "zipballUrl", "tarballUrl", "treeResourcePath",
               "treeUrl", "submodules", "parents"},
}
GLOBAL_SKIP = {"sponsorshipForViewerAsSponsor", "sponsorshipForViewerAsSponsorable", "isSponsoringViewer",
               "anyPinnableItems", "itemShowcase", "pinnedItemsRemaining", "projectsResourcePath", "projectsUrl",
               "totalSponsorshipAmountAsSponsorInCents", "hasSponsorsListing", "fundingLinks", "tempCloneToken", "repositoryCopilotCodeReviewSettings",
               "copilotCodeReviewRunnerConfiguration", "copilotCodeReviewSettings",
               "organizationCopilotCodeReviewPolicy", "resourcePath", "bodyText", "databaseId", "hovercard", "isReadByViewer",
               "suggestedReviewers", "checksResourcePath", "checksUrl", "stack", "stackEntry",
               "mergeQueue"}  # databaseId is kept where it is the REST id, see KEEP
KEEP = {"databaseId", "fullDatabaseId"}

# Small connections selected inline, with the cost-bearing `first` kept small. A node whose inline
# connection reports hasNextPage is paginated separately by the crawler (see collect.py INLINE_PAGINATE).
REF_LABEL = "{ totalCount pageInfo { hasNextPage endCursor } nodes { id name color description } }"
REF_ACTORS = "{ totalCount pageInfo { hasNextPage endCursor } nodes { __typename id login } }"
INLINE = {
    ("Issue", "labels"): "labels(first: 20) " + REF_LABEL,
    ("Issue", "assignees"): "assignees(first: 10) " + REF_ACTORS,
    ("PullRequest", "labels"): "labels(first: 20) " + REF_LABEL,
    ("PullRequest", "assignees"): "assignees(first: 10) " + REF_ACTORS,
    ("Discussion", "labels"): "labels(first: 20) " + REF_LABEL,
    ("PullRequest", "reviewRequests"):
        "reviewRequests(first: 10) { totalCount nodes { id asCodeOwner requestedReviewer"
        " { __typename ... on Node { id } ... on Actor { login } } } }",
    ("PullRequest", "closingIssuesReferences"):
        "closingIssuesReferences(first: 10) { totalCount nodes { id number repository { nameWithOwner } } }",
    ("Issue", "subIssues"):
        "subIssues(first: 20) { totalCount nodes { id number repository { nameWithOwner } } }",
    ("Release", "releaseAssets"):
        "releaseAssets(first: 50) { totalCount pageInfo { hasNextPage endCursor } nodes { ...F_ReleaseAsset } }",
    ("Repository", "repositoryTopics"): "repositoryTopics(first: 20) { nodes { topic { name } } }",
    ("Repository", "languages"): "languages(first: 20) { totalSize edges { size node { name } } }",
    # counts only, for the UI's "1.2k stars" - the stargazers themselves are paginated
    ("Repository", "stargazers"): "stargazers { totalCount }",
    ("Repository", "watchers"): "watchers { totalCount }",
    ("User", "followers"): "followers { totalCount }",
    ("User", "following"): "following { totalCount }",
    ("User", "repositories"): "repositories(privacy: PUBLIC) { totalCount }",
    ("Organization", "membersWithRole"): "membersWithRole { totalCount }",
    ("User", "status"): "status { emoji message indicatesLimitedAvailability createdAt updatedAt }",
    ("User", "socialAccounts"): "socialAccounts(first: 10) { nodes { provider displayName url } }",
    # the organizations themselves need read:org; the count does not
    ("User", "organizations"): "organizations { totalCount }",
    ("PullRequestReview", "comments"): "comments { totalCount }",
    ("PullRequestReviewThread", "comments"):
        "comments(first: 100) { totalCount pageInfo { hasNextPage endCursor } nodes { id } }",
}
# Selected on every type that has them, instead of the generic rule.
EVERYWHERE = {
    "reactionGroups": "reactionGroups { content reactors { totalCount } }",
}

# Identifying fields of a referenced node, selected when the referenced type has them.
REF_KEYS = ["login", "nameWithOwner", "number", "name", "title", "oid", "combinedSlug", "tagName"]
REF_WITH_REPO = {"Issue", "PullRequest", "Discussion"}
# Referenced by id only: reading anything else of a Team needs read:org, of a ProjectV2 read:project.
NO_REF_KEYS = {"Team", "EnterpriseTeam", "ProjectV2", "ProjectV2Item", "ProjectV2View"}
# Timeline item types that need the read:project scope to read at all. Projects are not part of
# the issue/PR view this dataset reproduces.
SKIP_TYPES = {"AddedToProjectV2Event", "RemovedFromProjectV2Event", "ProjectV2ItemStatusChangedEvent",
              "ConvertedFromDraftEvent"}
# A reference that is worth more than a reference: read in full where it is pointed at.
FULL_AT = {("PullRequestCommit", "commit"), ("PullRequestCommitCommentThread", "commit")}


def unwrap(t):
    is_list = False
    while isinstance(t, (GraphQLNonNull, GraphQLList)):
        if isinstance(t, GraphQLList):
            is_list = True
        t = t.of_type
    return t, is_list


class Gen:
    def __init__(self, schema):
        self.s = schema
        self.node = schema.get_type("Node")

    def possible(self, t):
        if isinstance(t, GraphQLObjectType):
            return [t]
        return list(self.s.get_possible_types(t))

    def is_node(self, t):
        return isinstance(t, GraphQLObjectType) and self.node in t.interfaces

    def ref(self, t):
        """Selection set for a pointer to a node (or a union/interface of nodes)."""
        poss = self.possible(t)
        parts = ["__typename"]
        if any(self.is_node(p) for p in poss):
            parts.append("id" if self.is_node(t) else "... on Node { id }")
        actor = self.s.get_type("Actor")
        actors = [p for p in poss if actor in p.interfaces]
        if actors:
            # One spread on the interface rather than one per type: per-type `name` on an
            # Organization inside the Assignee union demands an org scope; `login` via Actor
            # does not. Profile names are read with the profile, into the users table.
            parts.append("login" if t is actor else "... on Actor { login }")
        for p in sorted(poss, key=lambda x: x.name):
            if p in actors or p.name in NO_REF_KEYS:
                continue
            keys = [k for k in REF_KEYS if k in p.fields and self.selectable(p, k)
                    and isinstance(unwrap(p.fields[k].type)[0], (GraphQLScalarType, GraphQLEnumType))]
            if p.name in REF_WITH_REPO:
                # number and repository identify it; a title would repeat the parent's in every event
                keys = ["number", "repository { nameWithOwner }"]
            if keys:
                parts.append(" ".join(keys) if p is t else f"... on {p.name} {{ {' '.join(keys)} }}")
        return "{ " + " ".join(parts) + " }"

    def selectable(self, owner, name):
        f = owner.fields[name]
        if f.deprecation_reason is not None:
            return False
        if name.startswith("viewer") or name.endswith("HTML") or name.endswith("Html"):
            return False
        if name in GLOBAL_SKIP and name not in KEEP:
            return False
        if name in SKIP.get(owner.name, ()):
            return False
        if any(is_required_argument(a) for a in f.args.values()) \
                and (owner.name, name) not in INLINE:
            return False
        return True

    def fields(self, owner, depth):
        out = []
        for name in sorted(owner.fields):
            if (owner.name, name) in INLINE:
                out.append(INLINE[(owner.name, name)])
                continue
            if name in EVERYWHERE:
                out.append(EVERYWHERE[name])
                continue
            if not self.selectable(owner, name):
                continue
            t, _ = unwrap(owner.fields[name].type)
            if isinstance(t, (GraphQLScalarType, GraphQLEnumType)):
                out.append(name)
            elif t.name.endswith("Connection") or t.name == "PageInfo":
                continue
            elif (owner.name, name) in FULL_AT:
                out.append(f"{name} {{ ...F_{t.name} }}")
            elif isinstance(t, GraphQLObjectType) and not self.is_node(t):
                if depth >= 2:
                    continue
                inner = self.fields(t, depth + 1)
                if inner:
                    out.append(f"{name} {{ {' '.join(inner)} }}")
            elif isinstance(t, (GraphQLObjectType, GraphQLInterfaceType, GraphQLUnionType)):
                if isinstance(t, GraphQLInterfaceType) and not self.possible(t):
                    continue
                out.append(f"{name} {self.ref(t)}")
        return out

    def fragment(self, name):
        t = self.s.get_type(name)
        body = ["__typename"] + self.fields(t, 0)
        return f"fragment F_{name} on {name} {{\n  " + "\n  ".join(body) + "\n}\n"


def main():
    if len(sys.argv) > 1:
        sdl = open(sys.argv[1]).read()
    else:
        sdl = urllib.request.urlopen(SCHEMA_URL).read().decode()
    schema = build_schema(sdl)
    g = Gen(schema)
    names = list(FULL_TYPES)
    for u in TIMELINE_UNIONS:
        for p in schema.get_type(u).types:
            if p.name not in names and p.name not in SKIP_TYPES:
                names.append(p.name)
    print("# Generated by gen_query.py from GitHub's public GraphQL schema. Do not edit by hand.")
    print()
    for n in names:
        print(g.fragment(n))
    for u in TIMELINE_UNIONS:
        members = " ".join(f"...F_{p.name}" for p in schema.get_type(u).types if p.name not in SKIP_TYPES)
        print(f"fragment F_{u} on {u} {{\n  __typename {members}\n}}\n")


if __name__ == "__main__":
    main()
