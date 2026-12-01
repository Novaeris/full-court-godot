class_name FcOwnerBusiness
extends RefCounted
## The Owner business dashboard (D-079, UI/UX overhaul U6): the top of the Finances tab and the organisation chart of the Staff tab.
## Finances: the money at a glance (cash, debt, franchise value, payroll against the cap), fans and the arena (fan interest, brand, arena
## quality, the expected crowd against the seats, the ticket price against the suggestion), money over time (revenue and profit for every
## settled season), arena operations (projects under way, suites, practice and medical levels) and the business executive.
## Staff: the organisation as role cards (owner, front office, coaching, support) with each person's reputation and contract.
## model() and org_model() read only the controller and the world (tested); the view functions draw those dictionaries and nothing else.

const LEVEL_NAMES := ["None", "Basic", "Good", "Elite"]


## Everything the Finances dashboard shows, from the controller.
static func model(controller: FcGameController) -> Dictionary:
	var w := controller.state.world
	var b := controller.business()
	var year := controller.state.current_season
	var cap := w.rules_of_league(controller.league_id).cap
	var tickets := controller.ticket_plan_preview()
	var capacity := int(tickets.get("capacity", 0))
	var demand := int(tickets.get("demand", 0))
	var m := {"cash": b.cash, "debt": b.debt, "valuation": b.valuation, "payroll": w.payroll_of_team(b.id, year), "cap": cap.salary_cap, "hard_limit": cap.effective_limit(),
		"fan_interest": b.fan_interest, "brand": b.brand, "facilities": b.facilities_level, "ticket_price": b.ticket_price,
		"suggested_price": controller.suggested_ticket_price(), "capacity": capacity, "expected_crowd": mini(demand, capacity), "demand": demand,
		"marketing": b.marketing_budget, "series": controller.finance_series(), "projects": [], "levels": [], "executive": {}}
	var names := {}
	for option in controller.arena_project_options():
		names[str(option["key"])] = str(option["name"])
	for p in b.projects:
		m["projects"].append({"name": str(names.get(str(p["key"]), str(p["key"]).capitalize())), "seasons_left": int(p["seasons_left"])})
	for entry in [["Suites", b.suites_level], ["Practice facility", b.practice_level], ["Medical centre", b.medical_level]]:
		m["levels"].append({"name": entry[0], "level": int(entry[1]), "label": LEVEL_NAMES[clampi(int(entry[1]), 0, LEVEL_NAMES.size() - 1)]})
	var executive := w.staff_in_role(b.id, FcStaffRole.Id.BUSINESS_EXECUTIVE)
	if executive != null:
		m["executive"] = {"name": executive.identity.full_name(), "marketing": executive.skills.get_value("marketing"),
			"financial_acumen": executive.skills.get_value("financial_acumen"), "community_relations": executive.skills.get_value("community_relations")}
	return m


## The organisation chart: {"owner": team name, "tiers": [{"name", "people": [{"role", "name", "reputation", "experience", "until"}]}],
## "missing": [role names with nobody]}. Tiers: front office (GM, business), coaching (head and assistants), support (scouts, medical).
static func org_model(controller: FcGameController) -> Dictionary:
	var w := controller.state.world
	var tid := controller.state.user_team_id
	var tiers := [{"name": "Front office", "roles": [FcStaffRole.Id.GENERAL_MANAGER, FcStaffRole.Id.BUSINESS_EXECUTIVE]},
		{"name": "Coaching", "roles": [FcStaffRole.Id.HEAD_COACH, FcStaffRole.Id.ASSISTANT_COACH]},
		{"name": "Support", "roles": [FcStaffRole.Id.SCOUT, FcStaffRole.Id.MEDICAL]}]
	var out := {"owner": w.team_display_name(tid), "tiers": [], "missing": []}
	for tier in tiers:
		var people: Array = []
		for role in tier["roles"]:
			var found := false
			for sc in w.staff_contracts_of_team(tid, role):
				var member: FcStaffMember = w.staff.get_by_id(sc.staff_id)
				if member == null:
					continue
				found = true
				people.append({"role": FcStaffRole.display_name(role), "name": member.identity.full_name(), "reputation": member.reputation,
					"experience": member.experience_years, "until": sc.end_season()})
			if not found:
				out["missing"].append(FcStaffRole.display_name(role))
		out["tiers"].append({"name": tier["name"], "people": people})
	return out


# --- views ------------------------------------------------------------------------------------------------------------------

static func _flow() -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", FcUiTokens.SPACE_4)
	f.add_theme_constant_override("v_separation", FcUiTokens.SPACE_4)
	return f


static func _panel(title: String, node_name: String, min_width: int = 320) -> FcPanel:
	var p := FcPanel.new(title, FcPanel.Variant.RAISED)
	p.custom_minimum_size.x = min_width
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.name = node_name
	return p


static func _muted(text: String) -> Label:
	var l := FcUiTables.label(text, FcUiTokens.TYPE_SMALL)
	l.theme_type_variation = "MutedLabel"
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


## A labelled 0-100 meter (fan interest, brand, arena quality).
static func _meter(label: String, value: int, tip: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", FcUiTokens.SPACE_3)
	row.tooltip_text = tip
	var l := FcUiTables.label(label, FcUiTokens.TYPE_SMALL)
	l.custom_minimum_size.x = 110
	row.add_child(l)
	var bar := FcProgress.new(FcProgress.Variant.SUCCESS if value >= 60 else (FcProgress.Variant.ACCENT if value >= 40 else FcProgress.Variant.DANGER))
	bar.set_progress(float(value), 100.0)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar)
	var v := FcUiTables.label(str(value), FcUiTokens.TYPE_SMALL)
	v.theme_type_variation = "NumericLabel"
	v.custom_minimum_size.x = 30
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(v)
	return row


## The Finances dashboard (above the books and the league comparison).
static func dashboard(m: Dictionary) -> Control:
	var root := VBoxContainer.new()
	root.name = "BusinessDashboard"
	root.add_theme_constant_override("separation", FcUiTokens.SPACE_4)
	var kpis := FcKpiStrip.new()
	kpis.name = "MoneyStrip"
	kpis.set_items([{"label": "Cash", "value": FcUiTables.money(int(m["cash"]))}, {"label": "Debt", "value": FcUiTables.money(int(m["debt"]))},
		{"label": "Franchise value", "value": FcUiTables.money(int(m["valuation"]))},
		{"label": "Payroll", "value": FcUiTables.money(int(m["payroll"]))}])
	root.add_child(kpis)
	kpis.count_up()
	root.add_child(_muted("Payroll %s of a %s cap (hard limit %s)." % [FcUiTables.money(int(m["payroll"])), FcUiTables.money(int(m["cap"])), FcUiTables.money(int(m["hard_limit"]))]))
	var row := _flow()
	row.add_child(_fans_panel(m))
	row.add_child(_trend_panel(m))
	root.add_child(row)
	var row2 := _flow()
	row2.add_child(_operations_panel(m))
	row2.add_child(_executive_panel(m))
	root.add_child(row2)
	FcMotion.stagger(row.get_children() + row2.get_children())
	return root


static func _fans_panel(m: Dictionary) -> Control:
	var p := _panel("Fans and the arena", "FansPanel")
	p.add(_meter("Fan interest", int(m["fan_interest"]), "Rises with winning and community work; fills seats and sells merchandise."))
	p.add(_meter("Brand", int(m["brand"]), "Built by marketing and success; lifts sponsors and merchandise."))
	p.add(_meter("Arena quality", int(m["facilities"]), "Arena and facilities level; raised by arena projects."))
	var capacity := int(m["capacity"])
	if capacity > 0:
		var crowd := FcUiTables.label("Expected crowd %s of %s seats (%d%%)" % [_thousands(int(m["expected_crowd"])), _thousands(capacity),
			roundi(100.0 * int(m["expected_crowd"]) / capacity)], FcUiTokens.TYPE_BODY, true)
		crowd.name = "ExpectedCrowd"
		p.add(crowd)
		var seats := FcProgress.new(FcProgress.Variant.GOLD)
		seats.set_progress(float(m["expected_crowd"]), float(capacity))
		seats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.add(seats)
	var price_note := "Ticket $%d (suggested $%d, the price that just fills the arena today)" % [m["ticket_price"], m["suggested_price"]]
	p.add(_muted(price_note))
	return p


static func _trend_panel(m: Dictionary) -> Control:
	var p := _panel("Money over time", "TrendPanel", 360)
	var series: Array = m["series"]
	if series.size() < 2:
		p.add(_muted("Revenue and profit appear here season by season once two seasons are settled (%d so far)." % series.size()))
		if series.size() == 1:
			var only: Dictionary = series[0]
			var strip := FcKpiStrip.new()
			strip.set_items([{"label": "Revenue %d-%02d" % [only["year"], (int(only["year"]) + 1) % 100], "value": FcUiTables.money(int(only["revenue"]))},
				{"label": "Profit", "value": FcUiTables.money(int(only["profit"]))}])
			p.add(strip)
		return p
	var years: Array = []
	var revenue: Array = []
	var profit: Array = []
	for row in series:
		years.append("%d" % row["year"])
		revenue.append(float(row["revenue"]) / 1e6)
		profit.append(float(row["profit"]) / 1e6)
	var chart := FcLineChart.new([{"name": "Revenue", "values": revenue}, {"name": "Profit", "values": profit}], years,
		func(v) -> String: return "$%dM" % roundi(float(v)))
	chart.custom_minimum_size = Vector2(320, 200)
	chart.name = "MoneyChart"
	p.add(chart)
	return p


static func _operations_panel(m: Dictionary) -> Control:
	var p := _panel("Arena operations", "OperationsPanel")
	var projects: Array = m["projects"]
	if projects.is_empty():
		p.add(_muted("No arena project under way. Start one on the Arena and facilities page."))
	for project in projects:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", FcUiTokens.SPACE_2)
		line.add_child(FcUiIcons.rect("building-2", FcUiTheme.accent, 18))
		line.add_child(FcUiTables.label(str(project["name"]), FcUiTokens.TYPE_BODY))
		line.add_child(FcStatusChip.make("%d season%s left" % [project["seasons_left"], "" if int(project["seasons_left"]) == 1 else "s"], FcStatusChip.Tone.INFO))
		p.add(line)
	var levels := HFlowContainer.new()
	levels.add_theme_constant_override("h_separation", FcUiTokens.SPACE_2)
	for entry in m["levels"]:
		levels.add_child(FcStatusChip.make("%s: %s" % [entry["name"], entry["label"]], FcStatusChip.Tone.SUCCESS if int(entry["level"]) > 0 else FcStatusChip.Tone.NEUTRAL))
	p.add(levels)
	p.add(_muted("Marketing budget %s a year." % FcUiTables.money(int(m["marketing"]))))
	return p


static func _executive_panel(m: Dictionary) -> Control:
	var p := _panel("Business executive", "ExecutivePanel")
	var e: Dictionary = m["executive"]
	if e.is_empty():
		p.add(_muted("No business executive: sponsorships, marketing and overhead all suffer. Hire one on the Staff tab."))
		return p
	p.add(FcUiTables.label(str(e["name"]), FcUiTokens.TYPE_H3, true))
	p.add(_meter("Marketing", int(e["marketing"]), "Sponsorships and brand."))
	p.add(_meter("Financial acumen", int(e["financial_acumen"]), "Keeps overhead down."))
	p.add(_meter("Community", int(e["community_relations"]), "Grows fan interest."))
	return p


## The organisation chart of the Staff tab.
static func org_chart(o: Dictionary) -> Control:
	var root := VBoxContainer.new()
	root.name = "OrgChart"
	root.add_theme_constant_override("separation", FcUiTokens.SPACE_3)
	var owner := PanelContainer.new()
	owner.theme_type_variation = "HeroPanel"
	owner.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var owner_box := VBoxContainer.new()
	var caption := FcUiTables.label("OWNER", FcUiTokens.TYPE_SMALL)
	caption.theme_type_variation = "CaptionLabel"
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	owner_box.add_child(caption)
	var team := FcUiTables.label("You  ·  %s" % o["owner"], FcUiTokens.TYPE_H3, true)
	team.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	owner_box.add_child(team)
	owner.add_child(owner_box)
	root.add_child(owner)
	for tier in o["tiers"]:
		var head := FcUiTables.label(str(tier["name"]).to_upper(), FcUiTokens.TYPE_SMALL)
		head.theme_type_variation = "CaptionLabel"
		root.add_child(head)
		var row := _flow()
		for person in tier["people"]:
			row.add_child(_person_card(person))
		if (tier["people"] as Array).is_empty():
			row.add_child(_muted("Nobody in this part of the organisation yet."))
		root.add_child(row)
	var missing: Array = o["missing"]
	if not missing.is_empty():
		root.add_child(_muted("Open roles: %s. Hire on the People page below." % ", ".join(missing)))
	return root


static func _person_card(person: Dictionary) -> Control:
	var card := PanelContainer.new()
	card.theme_type_variation = "KpiPanel"
	card.custom_minimum_size.x = 210
	card.set_meta("org_person", true)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	var role := FcUiTables.label(str(person["role"]).to_upper(), FcUiTokens.TYPE_MICRO)
	role.theme_type_variation = "CaptionLabel"
	v.add_child(role)
	var name_label := FcUiTables.label(str(person["name"]), FcUiTokens.TYPE_BODY, true)
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(name_label)
	v.add_child(_muted("Reputation %d  ·  %d years in the game  ·  until %d" % [person["reputation"], person["experience"], person["until"]]))
	card.add_child(v)
	return card


static func _thousands(value: int) -> String:
	var digits := str(absi(value))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.substr(digits.length() - 3) + out
		digits = digits.substr(0, digits.length() - 3)
	return ("-" if value < 0 else "") + digits + out
