# Vehicle software and 37 CFR 201.40(b)(13)

Reviewed against the [November 27, 2026 eCFR snapshot](https://www.ecfr.gov/api/versioner/v1/full/2026-11-27/title-37.xml?section=201.40). This engineering summary does not determine the legality of a particular tune.

## Assess each operation

The exemption concerns the act of circumvention under [17 USC 1201(a)(1)](https://www.law.cornell.edu/uscode/text/17/1201). Document each of the following before relying on it.

1. Identify the lawfully acquired motorized land vehicle or marine vessel. Commercial vehicles and mechanized agricultural equipment in the covered class can qualify.
2. Identify the program contained in and controlling the vehicle or vessel. Programs accessed through separate subscription services are excluded.
3. Describe the function being diagnosed, repaired or lawfully modified. Explain why circumvention is necessary for that task. A lock alone establishes neither necessity nor the lawfulness of a change.
4. Confirm the purpose excludes unauthorized access to other copyrighted works. Check rights to use each calibration and image independently.
5. Review applicable emissions, safety and other requirements separately. The exemption supplies no defense to EPA or DOT rules. Acknowledgment in Flash Studio records the operator's statements only.

## Tools and publication

Under [17 USC 1201(a)(1)(E), (a)(2) and (b)](https://www.law.cornell.edu/uscode/text/17/1201), the user exemption does not extend to the separate restrictions on manufacturing, importing, offering, providing or trafficking in covered tools and services. Private storage alone does not resolve those questions. Review the design, commercially significant uses and marketing of any tool independently before developing or sharing it.

Keep credentials, licensed binaries, vehicle dumps and exported projects outside source control. The repository ignores the root private-flash directory and default project and consent filenames. Git ignores do not protect previously tracked files, forced additions, renamed exports or release attachments. Review staged files and release contents separately.

## DieselCairn implementation

Diagnosis, repair and lawful calibration work are design goals. Flash Studio supports offline projects, a single local acknowledgment scoped to a vehicle and module, and memory-only simulation. No acknowledgment unlocks a controller. A live implementation still needs independent target identification, validated package compatibility and authenticity, a supported programmer, stable power, backup, tested recovery, explicit confirmation, post-write verification and a fault scan.

Vehicle-side access controls — a module's ISO 14229 `0x27` seed/key challenge or an owner-supplied vehicle password — are the exemption's subject matter. Forging an OEM service-tool license, tool token or subscription credential is not: those authorize the vendor's software, and the separate-subscription-service exclusion applies. The application implements vehicle seed/key access and owner-supplied vehicle passwords only, and never tool-token forgery. Vehicle-specific recovered transforms stay outside source control.
