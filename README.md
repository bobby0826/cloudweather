☁️ CloudWeather

By Bobby Andreanidis

This project is a highly available weather app that is secure and deployed on AWS (Amazon Web Services). Users can search any city and retrieve the current weather, air quality index, UV index, and a 7-day forecast.

🌐 Live demo: https://dflrkeph0213q.cloudfront.net

Note: Searches only work while the backend is running. It is turned off when not in use to keep costs at $0.

Tip: For cities that share a name, add a country code. For example Tripoli,GR (Greece) vs. Tripoli,LY (Libya), or Paris,US for Paris, Texas.

Overview

The project has two halves: the website (HTML, CSS, JavaScript) that users can see, and the backend API (Java Spring Boot) that securely gets and combines weather data from two different providers.

The goal was to learn how to deploy an app the way companies do: containers, two data centers, a load balancer, strong security, and a very low operating cost.

Highlights
High availability: 2 containers in 2 Availability Zones. I stopped one during live traffic and 0 of 57 requests failed; AWS replaced it automatically in about 2 minutes.
Security: only CloudFront is public; the S3 bucket and load balancer are both private. The API key is stored in Secrets Manager, permissions follow least privilege, and 32/32 automated security checks pass.
Cost: runs on AWS Free Plan credits, $0 out of pocket, with start/pause/stop scripts.
Monitoring: CloudWatch dashboard plus email alarms for unhealthy containers, outages, and errors.
Architecture
VPC 10.0.0.0/16 · us-east-2 (Ohio)
Availability Zone B
Availability Zone A
HTTPS
/ (HTML, CSS, JS)OAC-signed
/api/*VPC origin
health-checked
health-checked
HTTPS
HTTPS
HTTPS
HTTPS
API key at startup
API key at startup
pull
pull
logs + metrics
logs + metrics
👤 User's browser
CloudFront CDNHTTPS + security headers
S3 bucketprivate
Internal ApplicationLoad Balancer(private subnets)
Fargate containerSpring Boot API
Fargate containerSpring Boot API
OpenWeather APIcurrent weather, air quality
Open-Meteo API7-day forecast, UV
Secrets Manager
ECRcontainer image
CloudWatchdashboard + alarms →email
Design principles
One public front door: CloudFront is the only internet-facing part, so there's only one entry point to secure.
Everything behind the door is private: S3, the load balancer, and the containers can't be reached directly.
No single point of failure: two containers in two Availability Zones, and a load balancer spanning both.
How a search works
The first trip: the browser downloads index.html, styles.css, and app.js from the private S3 bucket, through CloudFront.
The second trip, for the weather: a search makes the JavaScript call /api/weather?city=… through the same CloudFront address.
CloudFront forwards /api/* privately (through the VPC origin) to the internal load balancer, which picks a healthy container.
The backend uses the secret API key to call OpenWeather and Open-Meteo at the same time, combines the results, and returns JSON.
The browser then displays the weather details.
Tech Stack
Layer	Technology
Frontend	HTML, CSS, JavaScript (no frameworks)
Backend	Java 21, Spring Boot REST API
Weather data	OpenWeather, Open-Meteo
Containers	Docker, Amazon ECR
Compute	Amazon ECS on AWS Fargate
Networking	Amazon VPC, subnets, security groups, Application Load Balancer
Delivery	Amazon S3, Amazon CloudFront
Security	AWS IAM, AWS Secrets Manager
Monitoring	Amazon CloudWatch, Amazon SNS (email alerts)
Dev environment	GitHub Codespaces, Git, AWS CLI
Frontend

The frontend is built with HTML, CSS, and JavaScript, with no frameworks.

Features

City search, with suggested cities on a welcome card
Current weather: temperature, feels-like, high/low, humidity, wind
Today's highlights: UV index and air quality (with color-coded meters), visibility, pressure
7-day forecast, with "Today" highlighted
Weather-based backgrounds (clear, clouds, rain, snow, storm, mist, night)
A loading spinner, clear error messages, and an "Updated" time
Responsive: it rearranges itself for phones and tablets

How it was built

It was built with sample data first, so the design could be finished before the backend existed.
All data access is in one function (the data layer), so switching from sample data to the real API meant changing just one function.
It uses a relative URL (/api/weather), so the same code works locally and on AWS.

Security and accessibility

XSS prevention: data goes on the page with textContent, never innerHTML, so malicious input is shown as plain text and never runs.
Input validation before anything is sent (the backend validates again, since I never trust the client).
Reverse tabnabbing prevention: external links use rel="noopener noreferrer".
Accessibility: screen-reader labels; color is never the only signal (every color comes with a text label); respects users' reduced-motion settings.
Backend

My backend is a Java 21 + Spring Boot REST API with one endpoint: GET /api/weather?city=. It returns one clean JSON response containing everything the frontend needs.

Data: 4 calls to 2 providers

OpenWeather Geocoding: city name → coordinates, plus the official name and country
OpenWeather Current Weather: temperature, humidity, wind, pressure, visibility
OpenWeather Air Pollution: air quality index (1–5)
Open-Meteo: 7-day forecast and UV index (free, no API key)

How the code is organized

Controller: receives the request and validates the input
Service: the logic; combines everything
Clients: one per weather provider; the only code that talks to them
DTOs: the shape of the JSON response (the API contract the frontend relies on)

Protection and reliability

Input validation: only letters, spaces, and ' . , -, max 85 characters; blocks script and log injection
Clean error handling: correct status codes (400 bad input, 404 city not found, 429 too many requests, 503 provider down) with friendly JSON messages, and no internal details shown to users
Caching: results are saved for 10 minutes (up to 500 cities), so repeat searches are near-instant and use fewer API calls
Rate limiting: 20 searches per minute per user (a token bucket); health checks are exempt
Timeouts (3s to connect, 5s to read), so a slow provider can't freeze the app
Graceful degradation: if only air quality fails, the rest still shows (it says "Unavailable")
The API key never reaches logs: errors are logged without URLs, since URLs contain the key
Docker
The backend is packaged as a Docker image, so it runs exactly the same in my Codespace and on AWS.
AWS Fargate runs containers, so packaging the app was required for deployment.
The image uses a multi-stage build, runs as a non-root user, and never contains the API key.
AWS Infrastructure

Network

VPC in us-east-2 (Ohio), spanning 2 Availability Zones.
Public subnets: the containers live here to reach the weather APIs. They still can't be reached from outside due to firewalls.
Private subnets: the load balancer lives here, with no route to the internet at all.
No NAT gateway: intentionally left out to keep costs down.

Security groups (firewalls)

Component	Allowed in	Allowed out
Load balancer	Port 80, only from CloudFront	Port 8080, only to the containers
Containers	Port 8080, only from the load balancer	Port 443 (HTTPS) only

AWS's default "allow all outbound traffic" rule was removed to limit what an attacker could do if they got in.

Containers

ECR: a private storage for the Docker image; scans every image for known vulnerabilities; immutable tags (a version can never be overwritten).
ECS + Fargate: runs the containers, and AWS manages the servers.
ECS service: always keeps two running. Self-healing, and does rolling updates with automatic rollback if a new version fails.

Load balancer

Has no public IP address and sits in the private subnets. Only /api/* requests are forwarded to the containers; anything else gets a 404 at the load balancer.
Health checks every 15 seconds: 2 failures = no traffic, 2 successes = back in.
Connection draining: finishes in-flight requests before removing a container.
Drops invalid HTTP headers, which blocks some request-smuggling attacks.
Putting It Online
The 3 website files (index.html, styles.css, app.js) are stored in S3.
The bucket is fully private: Block Public Access is on, and direct access returns 403 Forbidden.

CloudFront, the front door

/ → S3 (website files, cached at edge locations)
/api/* → VPC origin → internal load balancer (not cached, since weather must be fresh)
HTTPS is enforced.

Origin Access Control (OAC), the lock between CloudFront and S3

CloudFront signs every request it makes to S3.
The bucket policy allows only this specific distribution to read files, and only to read (not list, upload, or delete).
This prevents the confused deputy problem, where any CloudFront distribution, including an attacker's, could read the bucket.

VPC origin: CloudFront usually sits outside the VPC. A VPC origin gives it a private door into the VPC to reach the internal load balancer. The load balancer never needs a public address, and nobody can skip to it directly.

Security
API key: never in the browser or in code; stored in Secrets Manager and given to the containers at startup.
Least privilege: the containers can only pull their image, write logs, and read one secret; the app itself has zero AWS permissions.
Private by default: only CloudFront is public; S3, the load balancer, and the containers aren't reachable directly.
Input checks and rate limiting block bad input and request floods.
Verified: 32/32 automated security checks pass (security-check.sh).
Real incident: GitHub push protection caught my API key before it was published; I removed it and rotated the key.

Full details: docs/security.md

Monitoring & Testing

Monitoring

A CloudWatch dashboard: traffic, response times, container health, errors
Email alarms if a container is unhealthy, the site is down, or errors spike

Testing

Load balancing: requests were split across both containers.
Failover: stopped a container during live traffic → 0 of 57 requests failed; AWS replaced it in about 2 minutes.
Security: 32/32 checks passed.

Details: docs/testing-results.md

Running It
Command	What it does
./infrastructure/scripts/start.sh	Brings everything online and reconnects CloudFront
./infrastructure/scripts/pause.sh	Stops the containers (fast restart)
./infrastructure/scripts/stop.sh	Stops everything billed by the hour ($0/day)
./infrastructure/scripts/status.sh	Shows what's currently running

Run locally (GitHub Codespaces): add an OPENWEATHER_API_KEY Codespaces secret, then:

bash
cd backend
./mvnw spring-boot:run -Dspring-boot.run.profiles=dev

Open port 8080 from the Ports tab.

Why I Built This Project

I wanted to do something that wasn't really in my niche. I had never directly worked with AWS, CloudFront, and these other online resources. I see the future evolution of technology and online-based things, so I decided to make something small by myself.

Challenges I Solved
The setup wizard added a costly NAT gateway, but luckily I caught and deleted it.
Created automatic start, stop, and pause scripts for easy use of the website.
Cities with the same name were showing up incorrectly, so I added support for the City,CountryCode format.
Future Improvements
A "Did you mean…?" location picker to help the user's experience
A more detailed display of weather data
Potentially making something like this for an actual company that could use it
<details> <summary><strong>Key terms (plain-English glossary)</strong></summary>
CloudFront: A Content Delivery Network that contains a huge network of servers all across the world (called edge locations). CloudFront is the only part of the project that is open to the internet. It makes the site fast anywhere. It keeps copies of my website files at locations near users, so someone in London would be served from the nearest possible location instead of us-east-2 (Ohio). It also directs traffic: website files come from S3, and anything with /api/ (requests to retrieve live data rather than view a static web page) goes to the backend. CloudFront also handles security at the door. It forces HTTPS and adds browser security protection.
CDN (Content Delivery Network): servers around the world that keep content close to users.
Edge locations: one of CloudFront's worldwide sites that keeps cached copies.
Load balancer: a traffic director that sits in front of my containers. It spreads requests across my containers so none get extremely overloaded. It checks their health every 15 seconds, and if a container fails two checks in a row, it stops sending traffic to that container.
Container: the backend program packaged together with everything it needs to run consistently across any environment. A container is a running copy of an image.
Docker image: a read-only package containing the app and everything it needs to run.
VPC (Virtual Private Cloud): my own private, isolated network inside AWS. Nothing gets in or out unless I allow it.
Availability Zone: a separate data center in an AWS Region with its own power and networking.
Subnet: a section of the VPC in one Availability Zone; public subnets can reach the internet, private ones can't.
Fargate: AWS runs the servers for you, so you only manage containers.
S3: Amazon's cloud file storage, where my website files live. Mine is private, and only CloudFront can read it.
API (Application Programming Interface): a way for programs to talk to each other. You send a request to an address and get data back.
API endpoint vs. API key: the endpoint (/api/weather) is the address the browser calls. The key is the secret password only my backend uses to call the weather providers.
JSON: a simple text format for sending data between platforms.
Cache: a temporary saved copy of an answer, so the same question doesn't have to be worked out again.
Rate limiting: a cap on how many requests one user can make in a period of time.
Frontend vs. backend: the frontend is what runs in the user's browser; the backend runs on the server and does the behind-the-scenes work.
XSS (Cross-Site Scripting): an attack where someone tries to sneak code into a webpage through input, like a search box, so it runs in other users' browsers.
HTTPS: an encrypted web connection, so nobody in between can read or change the data.
</details>

Weather data by OpenWeather and Open-Meteo.
