using System.Security.Claims;
using frontendnet.Models;
using frontendnet.Services;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;

namespace frontendnet;

public class AuthController(AuthClientService auth, BitacoraClientService bitacora) : Controller
{
    [AllowAnonymous]
    public IActionResult Index()
    {
        return View();
    }
[HttpPost]
[AllowAnonymous]
[ValidateAntiForgeryToken]
public async Task<IActionResult> IndexAsync(Login model)
{
    if (ModelState.IsValid)
    {
        try
        {
            // Esta función verifica en backend que el correo y contraseña sean válidos
            var token = await auth.ObtenTokenAsync(model.Email, model.Password);
            var claims = new List<Claim>
            {
                // Todo esto se guarda en la Cookie
                new(ClaimTypes.Name, token.Email),
                new(ClaimTypes.GivenName, token.Nombre),
                new("jwt", token.Jwt),
                new("refreshToken", token.RefreshToken),
                new(ClaimTypes.Role, token.Rol),
            };
            await auth.IniciaSesionAsync(claims);
            // Usuario válido
            if (token.Rol == "Administrador")
                return RedirectToAction("Index", "Productos");
            else
                return RedirectToAction("Index", "Home");
        }
        catch (HttpRequestException ex)
        {
            ModelState.AddModelError("Email", ex.Message);
        }
    }

    return View(model);
}

[AllowAnonymous]
public IActionResult Registro()
{
    return View();
}

[HttpPost]
[AllowAnonymous]
[ValidateAntiForgeryToken]
public async Task<IActionResult> RegistroAsync(RegistroUsuario model)
{
    if (ModelState.IsValid)
    {
        try
        {
            await auth.SolicitaRegistroAsync(model);
            TempData["RegistroMessage"] = "Te enviamos un codigo de 5 digitos a tu correo electronico.";
            return RedirectToAction(nameof(VerificarRegistro), new { email = model.Email });
        }
        catch (HttpRequestException ex)
        {
            ModelState.AddModelError("Email", ex.Message);
        }
    }

    model.Password = string.Empty;
    model.ConfirmPassword = string.Empty;

    return View(model);
}

[AllowAnonymous]
public IActionResult VerificarRegistro(string? email = null)
{
    if (string.IsNullOrWhiteSpace(email))
        return RedirectToAction(nameof(Registro));

    return View(new VerificarRegistro { Email = email, Codigo = string.Empty });
}

[HttpPost]
[AllowAnonymous]
[ValidateAntiForgeryToken]
public async Task<IActionResult> VerificarRegistroAsync(VerificarRegistro model)
{
    if (ModelState.IsValid)
    {
        try
        {
            await auth.VerificaRegistroAsync(model);
            TempData["SuccessMessage"] = "Cuenta creada correctamente. Ya puedes iniciar sesion.";
            return RedirectToAction(nameof(Index));
        }
        catch (HttpRequestException ex)
        {
            ModelState.AddModelError("Codigo", ex.Message);
        }
    }

    return View(nameof(VerificarRegistro), model);
}

[Authorize(Roles = "Administrador, Usuario")]
public async Task<IActionResult> SalirAsync()
{
    try
    {
        await auth.RevocaRefreshTokenAsync(User.FindFirstValue("refreshToken"));
        await bitacora.PostLogoutAsync();
    }
    catch (HttpRequestException)
    {
    }

    await HttpContext.SignOutAsync(CookieAuthenticationDefaults.AuthenticationScheme);
    return RedirectToAction("Index", "Auth");
}




}
