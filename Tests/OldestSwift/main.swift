import TypedHTML

// The site scripts/oldest-swift.sh builds and runs with the oldest Swift the package takes (decision 65).

struct Job: Sendable {
  let id: Int
  let title: String
  let isPaid: Bool
}

struct JobCard: FlowPart {
  let job: Job

  var content: [any Flow] {
    let tone: Class = job.isPaid ? "paid" : "open"
    return [
      Article(
        id: "job-\(job.id)", class: ["job", tone],
        children: [
          H2(children: [job.title]),
          Button(
            hx: Hx(
              request: .post(URLValue("/jobs/\(job.id)/close")),
              target: .closest("article,section"),
              trigger: [HxTrigger(.click, filter: "ctrlKey")], confirm: "Close this job?"),
            children: ["Close"]),
        ])
    ]
  }
}

let page = Main(children: [
  A(href: "/jobs", children: ["Every job"]),
  JobCard(job: Job(id: 7, title: "Paint & sand", isPaid: true)),
])
for refusal in page.check() {
  print("refused: \(refusal)")
}
print(page.render().html)
